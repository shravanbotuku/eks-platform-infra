#!/usr/bin/env bash
# Plans, applies or destroys the ArgoCD root from this machine. CI cannot do it: the
# cluster API is private, so you must be connected to the Client VPN first.
#   AWS_PROFILE=<profile> scripts/argocd.sh <environment> plan|apply|destroy
# Apply and destroy show the plan and ask you to type the environment name first.
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "usage: AWS_PROFILE=<profile> $0 <dev|qa|prod> plan|apply|destroy" >&2
  exit 2
fi
env="$1"
action="$2"

case "${env}" in dev | qa | prod) ;; *)
  echo "environment must be dev, qa or prod" >&2
  exit 2
  ;;
esac
case "${action}" in plan | apply | destroy) ;; *)
  echo "action must be plan, apply or destroy" >&2
  exit 2
  ;;
esac

if [ -z "${AWS_PROFILE:-}" ]; then
  echo "AWS_PROFILE is not set" >&2
  exit 1
fi

cd "$(dirname "$0")/.."
region="us-east-1" # keep equal to region in params/<env>
cluster="platform-${env}"

# The state bucket name holds the account ID, so it is read from the bootstrap
# state on this machine and never written to a file in the repository.
bucket="$(terraform -chdir=terraform/bootstrap output -raw state_bucket_name)"

# Fails early, with a clear reason, if the VPN is not connected.
endpoint="$(aws eks describe-cluster --name "${cluster}" --region "${region}" --query cluster.endpoint --output text)"
if ! curl --silent --insecure --max-time 8 --output /dev/null "${endpoint}/healthz"; then
  echo "Cannot reach ${cluster}'s API. Connect the Client VPN first (see the client-vpn project)." >&2
  exit 1
fi
echo "ok  cluster API reachable"

cd terraform/argocd
terraform init -input=false -reconfigure \
  -backend-config="bucket=${bucket}" \
  -backend-config="key=${env}/argocd.tfstate"

flags=(-input=false -var-file="params/${env}/terraform.tfvars")
[ "${action}" = destroy ] && flags+=(-destroy)

terraform plan "${flags[@]}" -out=tfplan
[ "${action}" = plan ] && exit 0

echo
read -r -p "Type '${env}' to ${action} this plan: " answer
if [ "${answer}" != "${env}" ]; then
  echo "Not applied." >&2
  exit 1
fi
terraform apply -input=false tfplan
