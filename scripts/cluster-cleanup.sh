#!/usr/bin/env bash
# Removes what the cluster itself created (load balancers, disks, Karpenter nodes) before
# Terraform destroys anything. None of it is in Terraform state, so a destroy would leave it
# running and billing. Connect the Client VPN first.
#   AWS_PROFILE=<profile> scripts/cluster-cleanup.sh <dev|qa|prod>
# It asks you to type the environment name. Safe to run again if a step times out.
# Environment: AWS_PROFILE (required), AWS_REGION (default us-east-1),
# WAIT_SECONDS (default 600): how long each step may take.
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

env="$1"
cluster="platform-${env}"
region="${AWS_REGION:-us-east-1}"
wait_seconds="${WAIT_SECONDS:-600}"

# A kubeconfig of its own, so kubectl can only reach this cluster, whatever the current context is.
KUBECONFIG="$(mktemp)"
export KUBECONFIG
trap 'rm -f "${KUBECONFIG}"' EXIT

vpc="$(aws eks describe-cluster --region "${region}" --name "${cluster}" --query cluster.resourcesVpcConfig.vpcId --output text)"
aws eks update-kubeconfig --region "${region}" --name "${cluster}" >/dev/null
if ! kubectl get namespaces >/dev/null; then
  echo "Cannot reach ${cluster}. Connect the Client VPN first." >&2
  exit 1
fi

echo "This removes the applications, load balancers, monitoring data and Karpenter nodes of ${cluster}."
read -r -p "Type '${env}' to continue: " answer
if [ "${answer}" != "${env}" ]; then
  echo "Nothing was changed." >&2
  exit 1
fi

# wait_until_gone <what> <command...>: repeats the command until it prints nothing.
# A command that fails stops the script, so an error is never taken for "nothing left".
wait_until_gone() {
  local what="$1" left
  local deadline=$((SECONDS + wait_seconds))
  shift
  while true; do
    if ! left="$("$@")"; then
      echo "Could not check ${what}." >&2
      exit 1
    fi
    [ -z "${left}" ] && break
    if [ "${SECONDS}" -ge "${deadline}" ]; then
      echo "Timed out. Still there (${what}):" >&2
      echo "${left}" >&2
      exit 1
    fi
    echo "   waiting for ${what}..."
    sleep 10
  done
  echo "ok  no ${what} left"
}

# Prints "kind/name" if the object exists, nothing if it does not.
find_object() { kubectl get "$@" --ignore-not-found -o name; }

echo "1. Stop ArgoCD from putting things back"
for object in statefulset/argocd-application-controller deployment/argocd-applicationset-controller; do
  if [ -n "$(find_object -n argocd "${object}")" ]; then
    kubectl -n argocd scale "${object}" --replicas=0
  fi
done

echo "2. Load balancers and their DNS records"
kubectl delete ingress --all --all-namespaces --timeout="${wait_seconds}s"
wait_until_gone "load balancers" aws elbv2 describe-load-balancers --region "${region}" \
  --query "LoadBalancers[?VpcId=='${vpc}'].LoadBalancerName" --output text

echo "3. Monitoring disks"
# Prometheus and Alertmanager carry a finalizer that only their operator removes. The operator runs in
# the same namespace, so delete them while it is still there, or the namespace never finishes deleting.
for kind in prometheuses.monitoring.coreos.com alertmanagers.monitoring.coreos.com; do
  [ -n "$(find_object crd "${kind}")" ] || continue
  objects="$(kubectl -n monitoring get "${kind}" -o name)"
  for object in ${objects}; do
    if ! kubectl -n monitoring delete "${object}" --ignore-not-found --timeout=60s; then
      # The operator is already gone, for example after a run that stopped half way.
      echo "   nobody left to release ${object}, removing its finalizer"
      kubectl -n monitoring patch "${object}" --type=merge -p '{"metadata":{"finalizers":null}}'
    fi
  done
done
kubectl delete namespace monitoring --ignore-not-found --timeout="${wait_seconds}s"
# Volumes of a "Retain" class stay on purpose; teardown-check.sh lists them.
wait_until_gone "volumes" kubectl get pv \
  -o 'jsonpath={.items[?(@.spec.persistentVolumeReclaimPolicy=="Delete")].metadata.name}'

echo "4. Applications, then Karpenter nodes"
# Application namespaces are the ones with a team label (gitops charts/tenant).
namespaces="$(kubectl get namespaces -l team -o 'jsonpath={.items[*].metadata.name}')"
for namespace in ${namespaces}; do
  kubectl -n "${namespace}" delete horizontalpodautoscalers,deployments --all --timeout="${wait_seconds}s"
done
if [ -n "$(find_object crd nodepools.karpenter.sh)" ]; then
  kubectl delete nodepool --all --timeout="${wait_seconds}s"
  wait_until_gone "Karpenter nodes" kubectl get nodeclaims -o name
fi
# Karpenter made the nodes' instance profile itself. It removes it when the node class is deleted.
if [ -n "$(find_object crd ec2nodeclasses.karpenter.k8s.aws)" ]; then
  kubectl delete ec2nodeclasses.karpenter.k8s.aws --all --timeout="${wait_seconds}s"
fi

echo
echo "Done. Next: scripts/argocd.sh ${env} destroy, then terraform-destroy (see docs/runbooks/rebuild.md)."
