#!/usr/bin/env bash
# Lists what is still in the account after a teardown. Read-only: it deletes nothing.
#   AWS_PROFILE=<profile> scripts/teardown-check.sh <dev|qa|prod>
# Exit code: 0 nothing left, 1 something is left, 2 a check could not run, so the answer is unknown.
# Environment: AWS_PROFILE (required), AWS_REGION (default us-east-1).
set -euo pipefail

case "${1:-}" in dev | qa | prod) ;; *)
  echo "usage: AWS_PROFILE=<profile> $0 <dev|qa|prod>" >&2
  exit 2
  ;;
esac
if [ -z "${AWS_PROFILE:-}" ]; then
  echo "AWS_PROFILE is not set" >&2
  exit 2
fi

platform="platform-$1" # every Terraform resource of this environment starts with this
region="${AWS_REGION:-us-east-1}"
results="$(mktemp -d)"
trap 'rm -rf "${results}"' EXIT

groups=()
labels=()

# query <group> <label> <aws arguments...>
# Runs one AWS query in the background. A file ending in .ok marks success, so a query that
# failed is never mistaken for one that found nothing.
query() {
  local id="${#labels[@]}"
  groups+=("$1")
  labels+=("$2")
  shift 2
  {
    if aws "$@" --region "${region}" --output text >"${results}/${id}" 2>"${results}/${id}.err"; then
      touch "${results}/${id}.ok"
    fi
  } &
}

# Costs money by the hour. Everything in the region counts, whoever made it: Karpenter and the
# load balancer controller create resources that are in no Terraform state.
query paid "EKS clusters" eks list-clusters --query 'clusters'
query paid "EC2 instances" ec2 describe-instances --query "Reservations[].Instances[?State.Name!='terminated'].InstanceId"
query paid "NAT gateways" ec2 describe-nat-gateways --query "NatGateways[?State!='deleted'].NatGatewayId"
query paid "Load balancers" elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName'
query paid "Elastic IPs" ec2 describe-addresses --query 'Addresses[].AllocationId'
query paid "Volumes" ec2 describe-volumes --query 'Volumes[].VolumeId'
query paid "Snapshots" ec2 describe-snapshots --owner-ids self --query 'Snapshots[].SnapshotId'
query paid "VPC endpoints" ec2 describe-vpc-endpoints --query 'VpcEndpoints[].VpcEndpointId'
query paid "Client VPN endpoints" ec2 describe-client-vpn-endpoints --query 'ClientVpnEndpoints[].ClientVpnEndpointId'
query paid "Databases" rds describe-db-instances --query 'DBInstances[].DBInstanceIdentifier'
query paid "Database snapshots" rds describe-db-snapshots --query 'DBSnapshots[].DBSnapshotIdentifier'
query paid "Web firewalls" wafv2 list-web-acls --scope REGIONAL --query 'WebACLs[].Name'
query paid "Load balancer log buckets" s3api list-buckets --query "Buckets[?starts_with(Name, '${platform}-alb-logs')].Name"
query paid "Log groups" logs describe-log-groups --query "logGroups[?contains(logGroupName, '${platform}')].logGroupName"

# Free, but they block the network destroy or the next rebuild.
query free "VPCs" ec2 describe-vpcs --filters Name=is-default,Values=false --query 'Vpcs[].VpcId'
query free "Unattached network interfaces" ec2 describe-network-interfaces --filters Name=status,Values=available --query 'NetworkInterfaces[].NetworkInterfaceId'
query free "Karpenter launch templates" ec2 describe-launch-templates --filters "Name=tag:karpenter.k8s.aws/cluster,Values=${platform}" --query 'LaunchTemplates[].LaunchTemplateId'
query free "Node instance profiles" iam list-instance-profiles --query "InstanceProfiles[?starts_with(InstanceProfileName, '${platform}')].InstanceProfileName"

# Stays between sessions on purpose. Shown so the small monthly cost is not a surprise.
query kept "State bucket" s3api list-buckets --query "Buckets[?starts_with(Name, '${platform}-tfstate-')].Name"
query kept "Image repositories" ecr describe-repositories --query 'repositories[].repositoryName'
query kept "DNS zones (\$0.50/month each)" route53 list-hosted-zones --query 'HostedZones[].Name'
query kept "Secrets (\$0.40/month each)" secretsmanager list-secrets --query "SecretList[?starts_with(Name, 'platform/$1/')].Name"
wait

# Encryption keys cost $1 a month until they are scheduled for deletion. Only the description
# says whose a key is, so each one is looked up.
key_check="ok"
live_keys=""
if key_ids="$(aws kms list-keys --region "${region}" --query 'Keys[].KeyId' --output text 2>/dev/null)"; then
  for key_id in ${key_ids}; do
    {
      if ! aws kms describe-key --region "${region}" --key-id "${key_id}" --output text \
        --query 'KeyMetadata.[KeyState,KeyId,Description]' >"${results}/key-${key_id}" 2>/dev/null; then
        touch "${results}/key-failed"
      fi
    } &
  done
  wait
  [ -e "${results}/key-failed" ] && key_check="failed"
  live_keys="$(cat "${results}"/key-* 2>/dev/null | awk -F '\t' -v owner="${platform} " '$1 != "PendingDeletion" && index($3, owner) == 1 { print $2 }' | xargs)"
else
  key_check="failed"
fi

left=0
unknown=0

# show <group>: prints one line per query. Account IDs inside names are hidden, because this
# output ends up in screenshots and logs.
show() {
  local id found
  for id in "${!labels[@]}"; do
    [ "${groups[${id}]}" = "$1" ] || continue
    if [ ! -e "${results}/${id}.ok" ]; then
      echo "  UNKNOWN  ${labels[${id}]}: $(tr -s '\r\n' ' ' <"${results}/${id}.err" | sed -E 's/[0-9]{12}/<account>/g')"
      unknown=1
      continue
    fi
    # An empty list is printed by the AWS CLI as nothing or as the word None.
    found="$(tr -s '\r\n\t' ' ' <"${results}/${id}" | sed -E 's/[0-9]{12}/<account>/g; s/^ ?None ?$//; s/ $//')"
    if [ -z "${found}" ]; then
      echo "  none     ${labels[${id}]}"
    elif [ "$1" = kept ]; then
      echo "  kept     ${labels[${id}]}: ${found}"
    else
      echo "  LEFT     ${labels[${id}]}: ${found}"
      left=1
    fi
  done
}

echo "${platform} in ${region}"
echo "Costs money:"
show paid
if [ "${key_check}" = failed ]; then
  echo "  UNKNOWN  Encryption keys: could not list them"
  unknown=1
elif [ -n "${live_keys}" ]; then
  echo "  LEFT     Encryption keys: ${live_keys}"
  left=1
else
  echo "  none     Encryption keys"
fi
echo "Free, but in the way:"
show free
echo "Kept on purpose:"
show kept

echo
if [ "${unknown}" -eq 1 ]; then
  echo "Some checks could not run, so this is not a clean result."
  exit 2
elif [ "${left}" -eq 1 ]; then
  echo "Something is left. Remove the LEFT items above."
  exit 1
fi
echo "Nothing left."
