# argocd

Installs ArgoCD on the cluster and, once the gitops repository is ready, creates the root Application that points
ArgoCD at it. Nothing else: ArgoCD manages every other object in the cluster, but never its own install.

| Resource | Purpose |
|---|---|
| Helm release `argocd` (chart `argo-cd`, pinned) | ArgoCD in the `argocd` namespace, on the system nodes (label `node-role=system`, tolerates `CriticalAddonsOnly`). Local admin only; Dex and notifications are off. |
| Helm release `argocd-root` (chart `argocd-apps`, pinned) | The root Application: automated sync with prune and self-heal, server-side apply. Created only when `create_root_application = true`. |

Cost: $0. It uses the existing system nodes and creates nothing in AWS.

## Why it is not applied by GitHub Actions

The cluster API is private, and a GitHub-hosted runner is outside the VPC. So this root is applied from an operator
machine over the Client VPN, with `scripts/argocd.sh`. The plan workflow, `terraform-apply` and `terraform-destroy`
leave it out. CI still checks it: format, validate, tflint, checkov, and the module tests.

A production setup would run this from a self-hosted runner inside the VPC instead, so the apply is still a reviewed
button press. That is a documented trade-off, not built here.

## What it needs

- The `network` and `cluster` roots applied (it looks the cluster, VPC, Karpenter node role and queue up by name).
- The Client VPN connected, and `aws` and `terraform` on the path. The Helm provider logs in with `aws eks get-token`,
  using your active `AWS_PROFILE`.

## Use

```bash
export AWS_PROFILE=lab-admin
scripts/argocd.sh dev plan
scripts/argocd.sh dev apply
```

The script reads the state bucket from the bootstrap state on this machine, checks that the API answers (a clear
error if the VPN is off), shows the plan, and asks you to type the environment name before it applies.

Open the UI without exposing it: `kubectl -n argocd port-forward svc/argocd-server 8080:443`, then
`https://localhost:8080`. The first admin password is generated inside the cluster and never enters Terraform state:

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
```

## What it tells the gitops repository

The root Application passes these as chart values to `root/` in `eks-platform-gitops`, so that repository holds no
cluster, network or account identifiers:

| Value | Used for |
|---|---|
| `environment` | Which environment's settings to follow |
| `region`, `clusterName`, `vpcId` | AWS Load Balancer Controller, ExternalDNS |
| `karpenterNodeRole` | `role` of the EC2NodeClass |
| `karpenterInterruptionQueue` | `settings.interruptionQueue` of the Karpenter chart |
| `gitopsRevision` | The branch or tag every child Application follows (same as `gitops_revision`) |
| `loadBalancerCidrs` | `external`: public subnet ranges; `internal`: internal load balancer subnet ranges. The tenant network rules let only these ranges reach an edge service. Found by the subnets `Tier` tag. |

## The root Application is off for now

`create_root_application = false` until `eks-platform-gitops` has its `root/` chart. Switching it on is a one-line
change in `params/<env>/terraform.tfvars` and a normal reviewed PR.

## Teardown

Destroy this root before the cluster. Order matters once the gitops repository has deployed things: delete the root
Application first and wait for ArgoCD to remove what it created (load balancers and volumes cost money), then run
`scripts/argocd.sh dev destroy`. The root Application has no deletion finalizer on purpose, because it would hang if
ArgoCD were removed before it. `scripts/teardown-check.sh` (planned) will list anything left.

## Upgrading ArgoCD

Change `argocd_chart_version` in the params, read the plan, apply. The chart's `crds.keep` is true, so the CRDs
stay after an uninstall.
