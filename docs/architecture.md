# Architecture

Status: final design, not yet built. Values are defaults for the `dev` environment and are all
variables, so anyone can clone the repo and set their own. Numbers in the README come only from real runs.

## 1. Goals

- **A platform layer, not a demo cluster.** Network, cluster, compute, identity, policy, ingress, secrets,
  observability and delivery, each with a clear owner.
- **Clone and use.** No account IDs, domains or names hard-coded. One file of inputs per environment, a
  preflight script, and a documented path from empty account to running app and back to empty.
- **One owner per object.** Terraform owns AWS and the ArgoCD install. ArgoCD owns everything inside the
  cluster after that. Nothing is managed by both.
- **No long-lived credentials.** SSO for people, GitHub OIDC for CI, EKS Pod Identity for workloads.
- **Secure by default, cheap by default.** Production settings are one variable away (NAT per AZ, interface
  endpoints, larger node groups), but the defaults keep a lab session around a few dollars.

## 2. Layers

| # | Layer | Owner | Repo / path | State |
|---|---|---|---|---|
| 0 | State bucket, GitHub OIDC provider, CI roles | Terraform | infra `terraform/bootstrap/` | local file (it creates the bucket) |
| 1 | Network: VPC, subnets, NAT, endpoints, flow logs, NACL, WAF, KMS | Terraform | infra `terraform/network/` | one key per environment |
| 2 | Cluster: EKS, node groups, access entries, EKS add-ons, Pod Identity, Karpenter AWS side | Terraform | infra `terraform/cluster/` | one key per environment |
| 3 | ArgoCD: Helm install and the root Application | Terraform | infra `terraform/argocd/` | one key per environment |
| 4 | Platform services | ArgoCD | gitops `platform/` | Git |
| 5a | Tenancy, AWS side: per-app IAM role, Pod Identity, secrets path, team access | Terraform | infra `terraform/tenants/` | one key per environment |
| 5r | Image registry: one ECR repository and one GitHub push role per service (ADR 21) | Terraform | infra `terraform/registry/` | one key, owned by dev |
| 5d | DNS zone and wildcard certificate (ADR 22) | Terraform | infra `terraform/dns/` | one key per environment, kept between rebuilds |
| 5s | Database: PostgreSQL for loan-review and its logins (ADR 23) | Terraform | infra `terraform/database/` | one key per environment |
| 5b | Tenancy, cluster side: namespaces, quotas, NetworkPolicy, RBAC, AppProjects | ArgoCD | gitops `tenants/`, `charts/` | Git |
| 6 | Applications: code, images, per-environment values | App teams, ArgoCD | apps | Git |

Both halves of layer 5 read the same onboarding files, `tenants/<team>/<app>.yaml` in the gitops repo.

- **Why layer 3 is separate:** the Helm and Kubernetes providers need a running, reachable cluster at plan
  time. Keeping them out of the cluster root means the first plan works in an empty account.
- **How layers find each other:** data sources by name and tag (VPC by `Name`, cluster by name), not
  `terraform_remote_state`. A layer never needs read access to another layer's state.
- **Order:** build 0 to 5, tear down 5 to 1. Controllers that create AWS resources (load balancers, volumes,
  Karpenter nodes) are cleaned up through Kubernetes before the cluster is destroyed.

## 3. Repositories

Three repositories, split by tool, owner and rate of change.

| Repo | Layers | Owner | Changes |
|---|---|---|---|
| `eks-platform-infra` (this repo, entry point) | Cloud and cluster (Terraform) | Platform team | Rarely, reviewed plans |
| `eks-platform-gitops` | Platform services and tenancy (ArgoCD, Helm, Kyverno) | Platform team | Weekly |
| `eks-platform-apps` | Applications (code, CI, per-environment values) | App teams, one folder per team | Many times a day |

How they connect, with no stored credentials:

- **infra to gitops:** Terraform creates the ArgoCD root Application pointing at `eks-platform-gitops`.
- **infra reads gitops:** the tenants root reads `tenants/*.yaml` from the public gitops repo at a pinned commit.
- **gitops and apps to cluster:** each app's Application uses `charts/app` from gitops and
  `deploy/values-<env>.yaml` from apps (multi-source). Both repos are public, so ArgoCD needs no credentials.
- **apps CI:** opens its digest-bump and promotion PRs in its own repo. No cross-repo writes.
- **Least privilege:** per environment, a read-only plan role (pull requests only) and an apply role that only
  jobs of the GitHub environment (main branch only) can use. The lab apply role has full access; production would give each root
  its own narrower role (the network role cannot touch EKS, the cluster role cannot touch the VPC). The apps role can only push to the apps' ECR
  repositories. The gitops repo needs no AWS role.
- **Order:** infra (bootstrap, network, cluster, argocd), then gitops syncs, then tenants, then apps.
  Each README lists what it requires, what it provides, and the next repo. Each repo tags releases; the
  quickstart lists which versions go together.

### eks-platform-infra

```
.github/              workflows (ci, terraform-plan, terraform-apply, terraform-destroy), CODEOWNERS, dependabot
terraform/
  bootstrap/          state bucket, GitHub OIDC provider, plan and apply roles
  network/            VPC, subnets, NAT, endpoints, flow logs, NACL, WAF
  cluster/            EKS, node groups, access entries, add-ons, Karpenter AWS side
  argocd/             ArgoCD Helm install and the root Application
  registry/           one ECR repository and one GitHub push role per service (account-wide, dev only)
  dns/                Route 53 zone and wildcard certificate of the environment, kept between rebuilds
  database/           PostgreSQL for loan-review, one login per service
  tenants/            per-app IAM role, Pod Identity, secrets path
                      Each root: main.tf, variables.tf, outputs.tf, versions.tf, backend.tf,
                      .terraform.lock.hcl, params/{dev,qa,prod}/terraform.tfvars
  modules/            our own reusable modules, plain aws_* resources, no registry modules
                      (no provider or backend blocks)
    network/ eks-cluster/ karpenter/ argocd/ addon-roles/ service-registry/ dns-zone/
    postgres-database/ tenant/
scripts/              preflight.sh, validate-all.sh, check-names.sh, teardown-check.sh, later up.sh, down.sh
docs/                 architecture.md, PLAN.md, later adr/, runbooks/, images/
evidence/             logs and screenshots from real runs
```

### eks-platform-gitops

```
root/                 root app: one Application per platform service + tenant ApplicationSets
platform/<service>/   values.yaml; chart from upstream at a pinned version
platform/config/      NodePools, EC2NodeClass, StorageClasses, IngressClasses, ClusterSecretStore
policies/             Kyverno ClusterPolicies + CLI tests
projects/             platform AppProject
charts/tenant/        namespace bundle: labels, quota, LimitRange, NetworkPolicy, RBAC
charts/app/           golden-path app chart
tenants/<team>/<app>.yaml   onboarding files + JSON schema
tenantsets/           ApplicationSets over tenants/
docs/onboarding.md    add an app in one PR
```

### eks-platform-apps

```
<team>/<app>/
  src/, Dockerfile, tests
  deploy/values-dev.yaml, deploy/values-prod.yaml
.github/workflows/    per-app build, scan, sign, push, digest-bump PR, promotion PR
CODEOWNERS            each team owns its folder
```

Splitting an app into its own repo later is one field in its tenant file (`repo`), after which its team's
AppProject can be limited to that repo.

- Roots are thin: they call modules and pass variables. A root is written once; each environment is a folder
  `params/<env>/terraform.tfvars`. Adding an environment is adding one folder per root and a few values.
- Selecting an environment: `terraform init -backend-config="key=<env>/<root>.tfstate" ...` then
  `terraform plan -var-file=params/<env>/terraform.tfvars`.
- Committed params hold sizes, CIDRs and flags only. Account IDs, the operator IP and tokens come from local
  or CI variables.

### Environments

`dev`, `qa` and `prod` are three complete platform instances: each has its own VPC, cluster, ArgoCD and
state. The same image digest is promoted dev, then qa, then prod. Only `dev` is built and run for real in this
project, and all measured evidence comes from it. `qa` and `prod` are validated, unapplied templates with
non-overlapping address ranges (`10.0.0.0/16`, `10.1.0.0/16`, `10.2.0.0/16`), so the three can be joined later.
Production use would also put each environment in its own AWS account (stated in Limits).

| | `dev` | `qa` | `prod` |
|---|---|---|---|
| VPC CIDR | `10.0.0.0/16` | `10.1.0.0/16` | `10.2.0.0/16` |
| NAT gateways | 1 | 1 | one per AZ |
| Interface endpoints | off | off | on |
| App nodes (Karpenter) | spot and on-demand | spot and on-demand | on-demand only |
| Admin UIs (ArgoCD, Grafana) | internal ALB, over the Client VPN | internal ALB, over the Client VPN | internal ALB |
| Applied in this project | yes, measured | no | no |
- Per-environment `params/<env>/terraform.tfvars` are committed (no secrets, no account IDs). A local
  `backend.hcl` and any `*.auto.tfvars` with personal values stay untracked.
- Every root commits `.terraform.lock.hcl`. Modules pin provider ranges; roots pin exact versions.

## 4. Naming and tags

Every name says what the thing is for. New code follows this too; `scripts/check-names.sh` and tflint enforce the
Terraform part in CI.

**Terraform names** (snake_case):

| What | Rule | Example |
|---|---|---|
| Resource and data source | The purpose, never `this`, `main` or `default` | `aws_vpc.platform`, `aws_nat_gateway.private_egress` |
| Settings of the same thing | The same label as the resource they belong to | `aws_s3_bucket.state`, `aws_s3_bucket_policy.state` |
| Trust policy document | `<role>_trust` | `push_trust`, `node_trust` |
| Other policy document | The label of the policy it fills | `aws_iam_role_policy.push`, `aws_iam_policy_document.push` |
| Module call | The module folder name | `module "service_registry"` |
| Local, variable, output | A full noun, never a bare `name` | `name_prefix`, `push_role_names` |
| Account, region, partition lookups | `current`, the only use of that word | `data.aws_region.current` |

**AWS names** (lower case with dashes): `<project>-<env>-<purpose>`, for example `platform-dev-karpenter-interruption`.

- Only the VPC and the EKS cluster use the bare prefix, `platform-dev`: the prefix is their name.
- Subnets, NAT gateways and other per-zone resources end in the zone: `platform-dev-private-us-east-1a`.
- S3 buckets end in the account ID, because bucket names are global.
- The registry is account-wide, so it has no environment: repositories are named after their service repository, and
  push roles `<project>-ecr-push-<service>`.
- IAM roles, KMS aliases, log groups and queues carry the prefix, so two clusters in one account never collide.
- State keys: `<env>/<root>.tfstate`.

- Default tags on every AWS resource: `Project`, `Environment`, `Layer`, `ManagedBy=terraform`, `Repository`.

## 5. Network

| Item | Default | Why |
|---|---|---|
| VPC | `10.0.0.0/16`, 3 AZs | Room for growth; spread across failure domains |
| Public subnets | `10.0.0.0/24`, `10.0.1.0/24`, `10.0.2.0/24` | Only ALB and NAT live here |
| Private subnets | `10.0.16.0/20`, `10.0.32.0/20`, `10.0.48.0/20` | Nodes and pods; VPC CNI gives each pod a VPC IP, so these are large |
| Internal load balancer subnets | `10.0.8.0/26`, `10.0.8.64/26`, `10.0.8.128/26` | Only the internal ALB. Pods filter by source range, so the ALB needs ranges no pod shares (ADR 20) |
| Database subnets | `10.0.4.0/24`, `10.0.5.0/24`, `10.0.6.0/24` | Reserved, no internet route |
| Free | `10.0.64.0/18` and up | Kept for later (more subnets, custom pod networking) |
| Kubernetes services | `172.16.0.0/16` | Set explicitly; outside the VPC range |
| NAT | 1 gateway (`one_nat_per_az = false`) | Lab cost; production sets `true` |
| S3 gateway endpoint | On | Free; image layers from ECR skip the NAT |
| Interface endpoints | Off (`enable_interface_endpoints`) | ECR, STS, EC2, SQS, logs; cost per AZ, so off in the lab |
| Flow logs | On, CloudWatch, KMS, 7 days | Audit trail at small cost |
| Default security group | No rules | Nothing uses it by accident |

Subnet tags: `kubernetes.io/role/elb=1` (public), `kubernetes.io/role/internal-elb=1` (internal load balancer subnets only), and
`karpenter.sh/discovery=<cluster>` on private subnets and the node security group. The discovery tag is
cluster-unique, so Karpenter never picks up another cluster's subnets.

### Route tables

| Table | Routes | Used by |
|---|---|---|
| Public (1, shared) | `0.0.0.0/0` to internet gateway | External ALB, NAT gateway |
| Private (1 per AZ) | `0.0.0.0/0` to NAT gateway; S3 prefix list to S3 endpoint | Nodes, pods |
| Internal load balancer (1, shared) | Local only | Internal ALB |
| Database (1, shared) | Local only | Reserved |

### Traffic paths

- **External:** internet, internet gateway, external ALB (public subnets), pods (private subnets).
- **Internal:** a client inside the VPC or over the Client VPN, internal ALB (internal load balancer subnets), pods.
- **Egress:** nodes and pods, NAT gateway, internet. ECR image layers go through the S3 endpoint instead.
- Nothing in a private or database subnet has a public IP.

### Two load balancers

| | External ALB | Internal ALB |
|---|---|---|
| Subnets / scheme | Public / `internet-facing` | Internal load balancer subnets / `internal` |
| IngressClass | `alb-external` | `alb-internal` |
| IngressGroup | `external` (one shared ALB) | `internal` (one shared ALB) |
| Reachable from | Internet (optionally allowlisted CIDRs) | VPC only |
| Workloads | External application; ArgoCD and Grafana only when `admin_ui_exposure = external` (operator IP only, for clones without a VPN) | Internal application; ArgoCD and Grafana by default (`admin_ui_exposure = internal`), reached over the Client VPN |
| DNS | Public records via ExternalDNS | The same public zone; the names resolve to private addresses, reachable only over the VPN |
| TLS | ACM wildcard | The same ACM wildcard |

Both ALBs are created by the AWS Load Balancer Controller from Ingress objects; Terraform creates neither.
A Kyverno policy allows `alb-external` only in namespaces labelled `exposure=external`, so an internal service
cannot be published by mistake. In the lab, the internal path is verified from a pod inside the cluster.
TCP/gRPC services can use an NLB (internal or external) through a `Service` of type `LoadBalancer`;
documented, not built.

### Workload placement and exposure

- **No pods or nodes in public subnets.** Public subnets hold only the external ALB and the NAT gateway. All
  nodes (managed groups and Karpenter) launch in private subnets only.
- The ALB uses target type `ip`: it sends traffic straight to pod IPs in the private subnets.
- **Only the frontend is public.** It is the only workload with an `alb-external` Ingress.
- **Backends are `ClusterIP` only.** The frontend calls them by in-cluster DNS. A backend gets an
  `alb-internal` Ingress only if something outside the cluster but inside the VPC must call it.
- **Databases** use a managed service (RDS) in the isolated database subnets. The security group allows the
  database port only from the cluster's own security group and, where switched on, the Client VPN's, never from an
  address range. NetworkPolicy then decides which pods may connect. Security Groups for Pods would do this per pod,
  but AWS does not support them on `t4g` nodes (ADR 23).
- Guardrails (Kyverno): `alb-external` Ingress only in namespaces labelled `exposure=external`; Service type
  `LoadBalancer` and `NodePort` denied unless explicitly allowed; NetworkPolicy so a backend accepts traffic
  only from the frontend.

### Edge protection and security layers

- **AWS WAF** web ACL on the external ALB (`enable_waf`, on by default): AWS managed rule groups (common rule
  set, known bad inputs, IP reputation) and a per-IP rate limit. Created by Terraform and attached
  through the `alb-external` ingress class, so no application can leave it off.
- **TLS policy** on both ALBs: TLS 1.2 minimum, TLS 1.3 preferred (`ELBSecurityPolicy-TLS13-1-2-2021-06`).
  HTTP only redirects to HTTPS.
- **ALB access logs** to an encrypted S3 bucket with public access blocked and short lifecycle expiry.
- **Network ACL on the database subnets:** inbound only the database port from the private subnet ranges,
  plus return traffic; everything else denied. Public and private subnets keep the default NACL; security
  groups do the filtering there.
- **Security group chain:**

| Security group | Inbound allowed from | Port |
|---|---|---|
| External ALB SG | Internet (or allowlisted CIDRs) | 443, 80 (redirect) |
| Internal ALB SG | VPC CIDR | 443, 80 (redirect) |
| Node / pod SG | ALB SGs (app ports), cluster SG, itself | App ports, kubelet, node-to-node |
| Database SG | Cluster SG (nodes and pods), Client VPN SG (administrators, dev) | DB port |

The load balancer controller creates and links the ALB SGs; Terraform owns the node, pod and database SGs.

### North-south and east-west traffic

- **North-south (into the cluster):** Kubernetes Ingress with the AWS Load Balancer Controller. No in-cluster
  ingress proxy is needed, because the ALB routes straight to pods. Gateway API is a later option with the same
  controller.
- **East-west (between services):** ClusterIP Services and Kubernetes NetworkPolicy, enforced by the VPC CNI.
- **No service mesh.** A mesh adds mTLS, retries and traffic shifting between services, but also a proxy or
  agent on every node and a second control plane to run and upgrade. For a platform this size, NetworkPolicy
  covers isolation. Mesh and mTLS are listed in Limits as a later addition.

### Created by the network layer

VPC, 9 subnets, 5 route tables, internet gateway, 1 NAT gateway and its Elastic IP, S3 gateway endpoint,
flow logs to a KMS-encrypted log group, locked default security group, database subnet NACL, WAF web ACL,
ALB access-log bucket, and the network layer KMS key. Cost while up: about $0.045/hour for the
NAT, about $0.01/hour for WAF, plus small log costs.

### Later (not built in v1)

Egress filtering (AWS Network Firewall or Route 53 Resolver DNS Firewall), multi-account hub-and-spoke with
Transit Gateway and centralized egress, IPv6, VPN or Direct Connect.

## 6. Cluster

- Version: 1.36, one below the newest in standard support, set in `terraform.tfvars`. Upgrading to the next
  version is a separate follow-up project. Upgrade policy `STANDARD`, so the cluster never moves to paid
  extended support.
- Endpoint: **private only**, no public endpoint. The API is reachable only from inside the VPC. Operators
  run `kubectl` over Client VPN (a separate project). Terraform here calls only AWS APIs, so CI never needs
  the Kubernetes API.
- The CI role that creates the cluster gets no Kubernetes access (`bootstrap_cluster_creator_admin_permissions`
  off). EKS installs no unmanaged add-ons (`bootstrap_self_managed_addons` off); all are managed and pinned.
- Authentication mode `API`: access entries only, no `aws-auth` ConfigMap.

| Access entry | Access policy | Scope |
|---|---|---|
| Platform admin (SSO role) | `AmazonEKSClusterAdminPolicy` | Cluster |
| Read-only (optional) | `AmazonEKSAdminViewPolicy` | Cluster |
| Each team (from tenant files) | `AmazonEKSEditPolicy` | Only that team's namespaces |
| Karpenter node role | `EC2_LINUX` entry type | Node join |
| CI | none | CI never talks to the cluster |

- Secrets envelope encryption with a cluster KMS key (rotation on).
- Control-plane logs: api, audit, authenticator to CloudWatch, KMS-encrypted, 7-day retention in the lab.
- EKS add-ons, versions pinned: VPC CNI (prefix delegation and network policy enabled), CoreDNS, kube-proxy,
  EKS Pod Identity Agent, EBS CSI driver, metrics-server.
- Pod Identity associations for VPC CNI, EBS CSI, Karpenter, Load Balancer Controller, ExternalDNS, External
  Secrets. No IRSA. The last three are in `modules/addon-roles`: External Secrets reads only
  `platform/<env>/*`, and the load balancer controller uses the policy its project publishes, unchanged.
- Nodes: AL2023, IMDSv2 required with hop limit 1 (pods cannot reach node credentials), encrypted gp3 root.

## 7. Compute

| Pool | Type | Default size | Runs |
|---|---|---|---|
| `system` | EKS managed node group, on-demand, Graviton | `dev`/`qa`: 2 x `t4g.medium`, min 2 max 3. `prod`: 3, one per AZ, min 3 max 4 | ArgoCD, Karpenter, CoreDNS, Kyverno, LB Controller, ExternalDNS, External Secrets. Taint `CriticalAddonsOnly=true:NoSchedule` |
| `general` | Karpenter NodePool | Limits: 8 vCPU, 32 GiB in the lab (below the account vCPU quotas) | All tenant apps and monitoring. arm64 and amd64, spot and on-demand |

- **Why a fixed system group:** Karpenter cannot run on nodes it creates. Platform controllers get a stable,
  tainted base; apps never land there.
- **Karpenter controller:** 2 replicas on system nodes, PodDisruptionBudget, spread across AZs.
- **NodePool `general`:** consolidation `WhenEmptyOrUnderutilized`, nodes expire after 7 days (regular
  patching), disruption budget of one node at a time, small and medium instance sizes only in the lab.
- **EC2NodeClass:** pinned AL2023 AMI alias, IMDSv2 with hop limit 1, KMS-encrypted gp3 root, subnets and
  security groups selected by the cluster-unique discovery tag.
- **vCPU quotas come first:** EC2 limits running vCPUs per account, separately for on-demand and for spot
  (standard families). A new account often starts at 8 of each, and the system nodes already use 4 on-demand.
  The NodePool limit stays below the quotas, or launches fail with `VcpuLimitExceeded`. Raise the quotas in
  Service Quotas before raising the limit.
- **Spot service-linked role:** EC2 needs `AWSServiceRoleForEC2Spot` before the first spot launch in an
  account. Karpenter may not create IAM roles, so `terraform/bootstrap` creates it once and keeps it.
- **Spot interruptions:** SQS queue and EventBridge rules (spot interruption, rebalance, instance state
  change) so Karpenter drains a node before AWS reclaims it.
- **Karpenter AWS side (Terraform, `modules/karpenter`):** a node role for the nodes it creates (same three
  policies as the system nodes, no CNI policy) with an `EC2_LINUX` access entry; a controller role bound to
  `kube-system/karpenter` by Pod Identity, with five scoped policies (EC2 changes only on resources tagged
  for this cluster, `PassRole` only for the node role); the interruption queue and its five EventBridge
  rules; and the `karpenter.sh/discovery` tag on the cluster security group. The chart's namespace and service account must match.
- **Placement by environment:** the NodePool in each environment's params decides the capacity types: `dev`
  and `qa` allow spot and on-demand, `prod` allows on-demand only. Teams do not configure it.

### Who owns what

| Object | Owner |
|---|---|
| Cluster, system node group, EKS add-ons, access entries, IAM, Pod Identity, SQS and EventBridge | Terraform |
| Karpenter chart, NodePool, EC2NodeClass, all other in-cluster objects | ArgoCD |

### Upgrades and patching (runbook in `docs/runbooks/`)

- **EKS version:** PR bumps the control plane, then the add-ons, then the system node group. Karpenter nodes
  follow by drift.
- **OS patches:** PR bumps the AMI version; the system group rolls one node at a time; Karpenter replaces its
  nodes inside the disruption budget. The 7-day expiry caps how old any node can get.

## 8. GitOps layer (ArgoCD)

### Install

- Terraform (`terraform/argocd/`) installs ArgoCD with Helm (pinned chart) and creates the root
  Application. Nothing else. ArgoCD upgrades are Terraform PRs with a reviewed plan; ArgoCD does not manage
  its own install, so it has one owner.
- Runs on system nodes (tolerates `CriticalAddonsOnly`). Single replica per component in the lab;
  `argocd_ha = true` switches to HA (two replicas of server, repo-server, ApplicationSet controller and
  application controller, Redis HA). Notifications are off in the lab.
- **Applied from an operator machine, not CI.** The API is private and a GitHub-hosted runner is outside the VPC,
  so `scripts/argocd.sh` runs the plan and apply over the Client VPN (ADR 19). The plan, apply and destroy
  workflows leave this root out; CI still validates, lints and tests it. Production would use a self-hosted
  runner in the VPC.
- Settings: annotation-based resource tracking (the default in ArgoCD 3), server-side apply for large CRDs on
  the root Application, `ignoreDifferences` for HPA-managed replicas (in the gitops repo). The admin password is
  generated inside the cluster (`argocd-initial-admin-secret`) and never enters Terraform state or Secrets Manager.
- **Contract with gitops:** the root Application passes `environment`, `region`, `clusterName`, `vpcId`,
  `karpenterNodeRole`, `karpenterInterruptionQueue`, `gitopsRevision` (the branch or tag every child Application
  follows) and `loadBalancerCidrs` (public and internal load balancer subnet ranges, never the private ones) as chart
  values to `root/`, so the gitops repository holds
  no cluster, network or account identifiers. The root Application is created only when
  `create_root_application = true`, after the gitops repository has its root chart.

### Layout

See section 3 for the `eks-platform-gitops` layout. Platform service Applications are multi-source: the
upstream chart at a pinned version plus `values.yaml` from the gitops repo. App settings per environment live
in `eks-platform-apps` at `<team>/<app>/deploy/values-<env>.yaml`.

### Sync waves

| Wave | Content |
|---|---|
| 0 | Karpenter |
| 1 | Kyverno, External Secrets |
| 2 | AWS Load Balancer Controller, ExternalDNS |
| 3 | Kyverno policies, NodePools and EC2NodeClass, IngressClasses, StorageClasses (`gp3` default, `gp3-retain`), ClusterSecretStore |
| 4 | kube-prometheus-stack |
| 5 | Tenant ApplicationSets |

Custom resources use `SkipDryRunOnMissingResource` and sit in a later wave than the chart that installs their
CRDs, so a fresh cluster syncs in one pass.

### Tenant ApplicationSets

- Each cluster runs its own ArgoCD, so the generators are filtered to the cluster's environment. The Git file
  generator reads `tenants/*/*.yaml` and keeps the apps whose `environments` list includes this environment.
  Per app they create:
  - a **namespace bundle** (`charts/tenant`) in the `platform` project: namespace, labels, quota,
    LimitRange, NetworkPolicy, RoleBinding;
  - the **app** (`charts/app` from gitops with `deploy/values-<env>.yaml` from apps) in the team's project.
- **AppProject per team:** sources only the repos named in the tenant file, destinations only that team's
  `<app>` namespace, no cluster-scoped objects, and ResourceQuota, LimitRange and NetworkPolicy denied so a
  team cannot loosen its own guardrails.

### Sync and promotion

- Platform: automated sync, prune, self-heal. Manual changes are reverted.
- `dev`: auto-syncs from `main`.
- `qa` and `prod`: auto-sync too, but change only through a reviewed promotion PR that copies the verified
  digest from `values-dev.yaml` to `values-qa.yaml`, then to `values-prod.yaml`. No click-to-deploy.
  Rollback is reverting the PR.

### Access

- UI on the internal ALB at `argocd.lab.shravanbotuku.dev`, reachable only over the Client VPN (the default,
  `admin_ui_exposure = internal`). `admin_ui_exposure = external` puts it on the external ALB, operator IP only,
  for clones that have no VPN. Until the ingress exists, `kubectl port-forward` works (see `terraform/argocd/README.md`).
- Sign-in with GitHub through Dex (`argocd_admin_github_user_id`): a GitHub OAuth App whose client secret lives in Secrets
  Manager and reaches the cluster through External Secrets. The account is personal, so there is no organization
  to restrict sign-in to. Anyone with a GitHub account can authenticate to Dex but gets no permissions: the
  default RBAC policy is empty and only the platform admin's numeric GitHub user ID is granted admin. Group names
  are not matched, because a GitHub organization could be named like that ID. The local admin
  account stays as a break-glass login.
- RBAC: no access by default, full access for the platform admin. Roles per team would need a GitHub organization.
- CI has no ArgoCD token. Repository is public, so no repo credentials; a private fork would use a GitHub App
  credential from Secrets Manager via External Secrets (documented).

### Recovery

ArgoCD keeps no state that matters. Rebuilding the layers from Git restores the same platform and apps; the
time is measured in the operations step.

### Evidence to capture

Fresh cluster to all waves Healthy (timed); a Git change syncing (timed from merge); a manual edit reverted
by self-heal; a team Application rejected for targeting another team's namespace; a prod promotion and its
rollback.

## 9. Ingress, DNS and TLS

- Two shared ALBs, external and internal (see section 5). HTTPS only, HTTP redirects to HTTPS.
- ACM wildcard certificate for the environment's zone (`*.lab.shravanbotuku.dev` for dev), DNS-validated. The zone
  and the certificate persist between sessions (`terraform/dns/`, ADR 22).
- ExternalDNS writes the records, through a Pod Identity role that can edit only that zone. The cluster root finds the
  zone by its tags and creates the role only if the zone exists, so apply `dns` before `cluster`.
- **Why not a token on the main domain:** a Cloudflare API token is scoped to a whole zone, so ExternalDNS holding one
  could change every record of that domain, including the personal website.
- ArgoCD and Grafana are exposed over HTTPS on the internal ALB, reachable over the Client VPN. With
  `admin_ui_exposure = external` they are limited to `operator_cidrs` instead.
- A domain is optional. Without one, skip the `dns` root and leave the environment out of `domains` in the gitops
  repo: no ExternalDNS, no ingress and no load balancer are created, and the platform and applications are opened
  with `kubectl port-forward`.

## 10. Security and policy

- Kyverno `Enforce` on app namespaces: no `:latest` or untagged images, run as non-root, CPU and memory
  requests and limits, read-only root filesystem, no privilege escalation.
- Kyverno `verifyImages` (step 10): only images signed by this repository's CI (cosign keyless) are admitted.
- Pod Security Standards `restricted` labels on app namespaces.
- Default-deny NetworkPolicy in app namespaces, with explicit allows (enforced by the VPC CNI network policy
  agent).
- Policies are tested in CI with the Kyverno CLI before they reach the cluster.
- KMS encryption for Secrets, EBS, CloudWatch logs and flow logs.

## 11. Delivery

| Trigger | Workflow | Role |
|---|---|---|
| Pull request | `ci`: fmt, validate, tflint, checkov, kubeconform, kyverno test, yamllint, gitleaks | none |
| Pull request | `terraform-plan`: plan for each changed root, posted as a comment on the PR | read-only plan role |
| Manual, from `main` | `terraform-apply` / `terraform-destroy`: pick environment and root, run workflow. No approval step: the reviewed PR is the approval | apply role, trusts only the GitHub environment (main branch only) |
| Merge in `eks-platform-apps` | per-app build: Trivy, SBOM, cosign sign, push to ECR by digest, digest-bump PR | ECR push role for that app only |

- Plans are never targeted. The apply workflow applies the plan it just showed for review.
- Every workflow takes the environment as input (`dev`, `qa`, `prod`). An environment is active once its GitHub
  secrets exist (secrets, not variables, because they contain the account ID); until then it is skipped in plans and refused in apply and destroy.
- ArgoCD deploys apps from Git. CI never talks to the cluster.
- Local apply with the same commands is supported for people running the lab by hand.

## 12. Tenancy and application onboarding

The platform hosts many applications from many teams. A team onboards an app with one file in one PR; the
platform creates everything else.

- **Tenant** = a team. A team owns one or more apps.
- **Namespace per app** (named `<app>`, one per cluster): separate quota, network rules, access and cost per
  app, even when one team runs both internal and external apps. The environment is the cluster.
- **Exposure per app:** `external` (external ALB with WAF), `internal` (internal ALB), `private` (no load
  balancer; typical for backends).

### Onboarding file

```yaml
# tenants/team-web/storefront.yaml
team: team-web
app: storefront
exposure: external          # external | internal | private
host: storefront             # storefront.<env>.<domain>
port: 8080
environments: [dev]         # platform environments this app is deployed to (dev | qa | prod)
size: small                  # small | medium | large -> quota and default resources
aws_access: [s3-read:assets-bucket]   # optional, mapped to a least-privilege IAM policy
secrets: true                # gets /<env>/storefront/* in Secrets Manager
allow_from: []               # apps allowed to call this one (NetworkPolicy), e.g. catalog-api: [storefront]
database: none               # none | postgres -> small RDS PostgreSQL in the database subnets
repo: https://github.com/<owner>/eks-platform-apps   # where the app's deploy values live
path: team-web/storefront
```

The file is validated in CI against a JSON schema before merge.

### What the platform creates

| Side | Created | Owner |
|---|---|---|
| AWS | ECR repository per service (immutable tags, scan on push, lifecycle) and its GitHub push role | Terraform, `registry/` |
| AWS | IAM role with only the requested access, Pod Identity association, Secrets Manager path, team access entry scoped to its namespaces | Terraform, `tenants/` |
| Namespace | Labels (team, app, env, exposure, cost-center), Pod Security `restricted`, ResourceQuota and LimitRange by `size`, default-deny NetworkPolicy with only needed allows (ALB, same app, DNS, monitoring), RoleBinding for the team | ArgoCD, `charts/tenant` |
| ArgoCD | AppProject per team: only its repo as source, only its namespaces as destination, no cluster-scoped objects | ArgoCD |
| App | `charts/app` (golden path): non-root, read-only root filesystem, probes, requests and limits, HPA, PDB, topology spread, ServiceMonitor, Ingress matched to `exposure` | ArgoCD ApplicationSet, Git file generator |

Deleting the file offboards the app: ArgoCD prunes the cluster side and Terraform destroys the AWS side.

### Guardrails (Kyverno, tested in CI)

- Ingress class must match the namespace `exposure` label; `private` apps get no load balancer.
- Hostnames only under the platform domain.
- Images only from the platform ECR, signed, never `:latest`.
- Required labels on every workload (cost allocation by team and app).
- Spot versus on-demand is decided per environment by the NodePool, not by the app.

### Demo tenants

| Team | App | Exposure | Proves |
|---|---|---|---|
| `team-web` | `storefront` (frontend) | external | Public through WAF and the external ALB |
| `team-web` | `catalog-api` (backend) | private | Reachable only from `storefront`; reads a secret via External Secrets |
| `team-ops` | `status-board` | internal | Internal ALB, VPC only |

The demo apps are deployed to `dev`, the only environment applied in this project. Promotion to `qa` and
`prod` is shown as pull requests that change `values-qa.yaml` and `values-prod.yaml`; it is not run.

## 12a. Application deployment

### Demo apps (Go, distroless, multi-arch)

| App | Exposure | Does | Proves |
|---|---|---|---|
| `storefront` | external | Web page listing products fetched from `catalog-api` | WAF, external ALB, public DNS, TLS |
| `catalog-api` | private | REST API serving products from PostgreSQL | No load balancer, callable only from `storefront`, DB in isolated subnets, secrets from Secrets Manager |
| `status-board` | internal | Page showing platform and app health | Internal ALB, VPC only |

The `database` root creates RDS PostgreSQL (`db.t4g.micro`) for loan-review in the database subnets, encrypted, with
IAM sign-in: each service (`api`, `audit`) has its own service account and IAM role, and no password. Database
administrators sign in with their AWS SSO role over the Client VPN. The only password is the emergency
administrator's, in Secrets Manager and never in the Terraform state.

### Image pipeline (per app, GitHub OIDC, no stored keys)

- **Pull request:** unit tests, lint, Dockerfile lint, Trivy scan of code and dependencies.
- **Merge:** multi-arch build (arm64, amd64), Trivy image scan failing on HIGH/CRITICAL, SBOM (Syft), push to
  the app's ECR repo tagged `git-<commit>` (immutable), cosign keyless signature and SBOM attestation, then
  a bot PR setting the new digest in `deploy/values-dev.yaml`.
- The CI role can push only to that app's ECR repo. It cannot reach the cluster.

### Golden-path chart (`charts/app`)

Teams set image digest, port, replicas, environment variables and size. The chart provides:

- Security context: non-root, read-only root filesystem, no privilege escalation, capabilities dropped,
  seccomp `RuntimeDefault`.
- Startup, readiness and liveness probes; requests and limits by `size`; HPA on CPU; PDB (min 1 available);
  topology spread across AZs and nodes.
- Dedicated ServiceAccount linked to the app's IAM role by Pod Identity.
- ClusterIP Service; an Ingress only if `exposure` is not `private`, with the matching class, host,
  certificate, IngressGroup, TLS policy, and WAF for external.
- NetworkPolicy allows: ALB subnets (exposed apps), apps in `allow_from` (same environment only), DNS,
  monitoring.
- ExternalSecret for `/<env>/<app>/*` when `secrets: true`; ServiceMonitor for `/metrics`.

Every default passes the Kyverno policies, so an app deployed with the chart is compliant without extra work.

### Zero-downtime rollout

Rolling update with `maxUnavailable: 0`, ALB pod readiness gates (a new pod gets traffic only after the ALB
marks it healthy), and a short `preStop` delay with graceful shutdown so old pods finish in-flight requests.
Verified with a load test during a rollout; the measured error count goes in the README.

### Environments

The environment is the cluster (see section 3). What differs per environment lives in `params/<env>` and
`deploy/values-<env>.yaml`:

| | `dev` | `qa` | `prod` |
|---|---|---|---|
| Hostname | `<app>.dev.<domain>` | `<app>.qa.<domain>` | `<app>.<domain>` |
| Nodes | Spot and on-demand | Spot and on-demand | On-demand only |
| Replicas | 1 | 1 | 2+, HPA |
| Changes | Auto-synced from bot PRs | Promotion PR, same digest | Promotion PR, same digest |

Environments share no network: an app in one environment cannot reach another environment's cluster.

### Configuration, logs and metrics

Non-secret config as environment variables in `values-<env>.yaml`; secrets only in Secrets Manager, read
through External Secrets with the app's own Pod Identity role. JSON logs to stdout, shipped to CloudWatch by
Fluent Bit (observability step); Prometheus metrics on `/metrics`; per-app dashboard and alerts labelled with
the owning team.

### Evidence to capture

Signed image deployed and unsigned image blocked; `catalog-api` refusing anything but `storefront`;
`status-board` unreachable from the internet and reachable inside the VPC; load test across a rollout; a
promotion PR and its rollback.

## 13. Operations

- `scripts/preflight.sh`: checks tools and versions, AWS identity, region, and that names are free.
- `scripts/up.sh` / `down.sh`: run the layers in order, with teardown removing ingresses, volumes and
  Karpenter nodes first. Karpenter creates instances, launch templates and instance profiles that are not in
  Terraform state: delete the NodePools and wait for those nodes to go before destroying the `cluster` root,
  or they keep running and the `network` destroy fails on their network interfaces.
- `scripts/teardown-check.sh <env>`: lists anything left that costs money (clusters, instances, NAT gateways, load
  balancers, volumes, databases, keys and more) or blocks the next rebuild (VPCs, network interfaces, Karpenter's
  launch templates and instance profiles). Read-only. Exits 1 if something is left and 2 if a check could not run,
  so a failed login never looks like a clean account.
- Runbooks in `docs/runbooks/`: EKS version upgrade, add-on upgrade, break-glass access, recovering a stuck
  ArgoCD sync.

## 14. Cost (estimate, verified against current prices before any apply)

| Item | Approx. per hour |
|---|---|
| EKS control plane | $0.10 |
| NAT gateway (1) | $0.045 + data |
| System nodes (2 x t4g.medium) | ~$0.07 |
| Karpenter nodes (spot) | ~$0.02-0.05 |
| 2 ALBs, external and internal (when ingress is on) | ~$0.045 |
| WAF web ACL + managed rules | ~$0.01 + requests |
| RDS PostgreSQL `db.t4g.micro` for loan-review, with disk, key and secret | ~$0.021 |
| **Total** | **about $0.31-0.34** |

Between sessions only the state bucket, the image registry (a few cents) and the DNS zone with its certificate
(about $0.50 a month) remain.

## 15. Diagrams (docs/images, PNG + editable SVG)

1. Overview: layers and owners.
2. Network: VPC, subnets per AZ, NAT, endpoints, security groups.
3. Compute: system nodes vs Karpenter nodes, taints, interruption flow.
4. Request flow: internet to frontend to backend to database; VPC client to internal app.
5. Onboarding: one tenant file to AWS side (Terraform) and cluster side (ArgoCD).
6. GitOps: Git, ArgoCD app-of-apps, ApplicationSets, Kyverno admission.
7. Delivery: PR checks, OIDC roles, approval gate, digest-bump flow.

## 16. ADRs (docs/adr)

1. Single account and us-east-1 for the reference environment.
2. SSO, GitHub OIDC and Pod Identity: no IAM users or keys.
3. (Superseded by 17.) Community VPC and EKS modules behind thin local modules.
4. One state per layer, S3 native locking, layers linked by data sources.
5. Network: single NAT and no interface endpoints by default.
6. Terraform bootstraps ArgoCD only; one owner per object.
7. Access entries only, no `aws-auth`.
8. Pod Identity over IRSA.
9. Tainted system node group plus Karpenter, over Cluster Autoscaler.
10. ExternalDNS with a pluggable DNS provider.
11. Apply through an approved GitHub workflow.
12. Signed images enforced at admission.
13. One platform instance per environment (params folders), namespace per app, onboarded by one file.
14. Ingress with the AWS Load Balancer Controller, no service mesh.
15. Graviton system nodes.
16. Three repositories: infra, gitops, apps.
17. Own Terraform modules written as plain resources, no community registry modules.
18. Private-only EKS API endpoint; operator access over Client VPN.
19. ArgoCD is applied from an operator machine over the VPN, not by CI: a GitHub-hosted runner cannot reach the private API.
20. The internal ALB gets dedicated subnets with no nodes or pods, so network rules can allow the load balancer by
    source range without allowing every pod.
21. Image repositories (each named after its service repository) and their GitHub push roles live in their own `registry` root, not in `tenants`: ECR names
    are account-wide, one image is promoted from dev to prod by digest, and the images survive a teardown of the
    environments. Each push role trusts one service repository's main branch and pushes only to its own repository.
22. Each environment publishes its names in its own Route 53 zone, a sub-domain delegated once with an NS record, in
    its own `dns` root that is kept between rebuilds: a new zone gets new name servers, so destroying it would mean
    repeating the manual delegation. ExternalDNS can edit only that zone and no DNS token is stored.
23. The database has its own `database` root and accepts connections from the cluster's security group, with NetworkPolicy
    choosing the pods: Security Groups for Pods do not work on `t4g` nodes. Services sign in with IAM through Pod
    Identity (15-minute tokens, one role per service) instead of stored passwords, and administrators do the same over
    the VPN. The one remaining password is a write-only value, so it never enters the Terraform state.

## 17. Limits (stated in the README)

Single AWS account for all environments (production would use one account per environment); only `dev` is applied; single NAT by default; no egress firewall or DNS
filtering; no Transit Gateway or centralized egress; no service mesh or mTLS; no cluster backup or DR; lab sizing. Built to regulated controls, not certified compliant.
