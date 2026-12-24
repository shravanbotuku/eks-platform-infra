# argocd

Installs ArgoCD on the cluster and, once the gitops repository is ready, creates the root Application that points
ArgoCD at it. Nothing else: ArgoCD manages every other object in the cluster, but never its own install.

| Resource | Purpose |
|---|---|
| Helm release `argocd` (chart `argo-cd`, pinned) | ArgoCD in the `argocd` namespace, on the system nodes (label `node-role=system`, tolerates `CriticalAddonsOnly`). Sign-in with GitHub when configured (below), plus the local admin; notifications are off. |
| Helm release `argocd-root` (chart `argocd-apps`, pinned) | The root Application: automated sync with prune and self-heal, server-side apply. Created only when `create_root_application = true`. |
| Security group `platform-<env>-internal-balancer` | Lets only the Client VPNs in `vpn_security_group_names` reach the internal load balancer, on port 443. Not created when the list is empty. |
| Security group `platform-<env>-dashboards-balancer` | Lets the Client VPNs in `dashboards_vpn_security_group_names` reach Grafana's own load balancer, on port 443. Not created when the list is empty. |

Cost: $0. It uses the existing system nodes; a security group is free.

## Why it is not applied by GitHub Actions

The cluster API is private, and a GitHub-hosted runner is outside the VPC. So this root is applied from an operator
machine over the Client VPN, with `scripts/argocd.sh`. The plan workflow, `terraform-apply` and `terraform-destroy`
leave it out. CI still checks it: format, validate, tflint, checkov, and the module tests.

A production setup would run this from a self-hosted runner inside the VPC instead, so the apply is still a reviewed
button press. That is a documented trade-off, not built here.

## What it needs

- The `network` and `cluster` roots applied (it looks the cluster, VPC, Karpenter node role and queue up by name).
- The Client VPN created and connected, and `aws` and `terraform` on the path. The Helm provider logs in with `aws eks get-token`,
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

## Sign-in with GitHub

On when the environment has a DNS zone (`dns` root) and `argocd_admin_github_user_id` is set. Anyone with a GitHub
account can authenticate, but gets no permissions; only that user ID is admin. The local admin account stays, as a way
in if GitHub or the secret is broken.

Two steps are done once, by hand, so the client secret never enters Git or Terraform state:

1. On GitHub: Settings, Developer settings, OAuth Apps, New OAuth App. Callback URL
   `https://argocd.<domain>/api/dex/callback`.
2. Store its ID and secret in Secrets Manager (about $0.40 a month). `read -s` keeps them out of the shell history:

   ```bash
   read -r -p "Client ID: " id && read -r -s -p "Client secret: " secret && echo
   aws secretsmanager create-secret --region us-east-1 --name platform/dev/argocd/dex-github \
     --secret-string "{\"clientID\":\"$id\",\"clientSecret\":\"$secret\"}" --query Name --output text
   unset id secret
   ```

The gitops repository copies it into the cluster and creates the web address.

Do this before the root Application is switched on. With a DNS zone the gitops repository expects
`platform/<env>/grafana/admin` (keys `admin-user`, `admin-password`), and with GitHub login also
`platform/<env>/argocd/dex-github`. ArgoCD waits for each wave to be healthy: without the Grafana entry the
applications are not installed, and without the GitHub entry monitoring is not installed either.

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
| `domains` | The environment's DNS zone name, only when a zone exists |
| `imageRegistry` | ECR address put in front of each service's image name |
| `webAclArn` | Web firewall of the external load balancer; empty when `enable_waf = false` |
| `accessLogsBucket` | Bucket for the access logs of both load balancers |
| `internalBalancerSecurityGroup` | Security group of the internal load balancer; empty without a VPN |
| `dashboardsBalancerSecurityGroup` | Security group of Grafana's own load balancer; empty: Grafana shares the internal one |
| `argocdGithubLogin` | Whether to copy the GitHub login secret into the cluster |
| `databases` | Address, port, name and subnet ranges of each application's database, found by its tags. Empty until the `database` root is applied; apply this root again after that, and the services switch from memory to PostgreSQL |
| `loadBalancerCidrs` | `external`: public subnet ranges; `internal`: internal load balancer subnet ranges. The tenant network rules let only these ranges reach an edge service. Found by the subnets `Tier` tag. |

## The root Application

`create_root_application = true` in `params/dev` makes ArgoCD install everything in the `root/` chart of
`eks-platform-gitops`. With `false`, ArgoCD is installed alone.

## Teardown

Run `scripts/cluster-cleanup.sh <env>` first, then `scripts/argocd.sh <env> destroy`; see [the runbook](../../docs/runbooks/rebuild.md#take-it-down). `terraform-destroy` refuses the `cluster` root while this root still has resources. What the script does, and why:

Destroy this root before the cluster. Order matters once the gitops repository has deployed things: delete the root
Application first and wait for ArgoCD to remove what it created (load balancers and volumes cost money), then run
`scripts/argocd.sh dev destroy`. The root Application has no deletion finalizer on purpose, because it would hang if
ArgoCD were removed before it. After the last root is destroyed, `scripts/teardown-check.sh dev` lists anything left.

## Upgrading ArgoCD

Change `argocd_chart_version` in the params, read the plan, apply. The chart's `crds.keep` is true, so the CRDs
stay after an uninstall.
