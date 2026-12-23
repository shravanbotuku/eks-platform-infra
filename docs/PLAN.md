# Build plan (working note)

Design: `docs/architecture.md`. Three repos, built one at a time, in this order. All Terraform lives under `terraform/`:
one root per layer; each environment (`dev`, `qa`, `prod`) is a `params/<env>/terraform.tfvars` per root. Only `dev`
is applied; `qa` and `prod` are validated templates. Plans run on pull requests and apply runs from `main` by workflow dispatch, both in GitHub Actions. Each step is one branch and
one pull request (Conventional Commits, squash-merge). A step is done when CI passes, it has been applied and
verified for real where it touches AWS, and its docs are written.

## eks-platform-infra (now)

| Step | Branch | What |
|---|---|---|
| 0 | `feature/restructure` | `terraform/` folder, roots with `params/{dev,qa,prod}`, per-environment design |
| 1 | `repo-setup` (merged) | Governance files, CI quality gate (fmt, validate, tflint, checkov, gitleaks), preflight script |
| 2 | `feature/bootstrap` | State bucket, GitHub OIDC provider, plan and apply roles per environment |
| 3 | `feature/network` | VPC, subnets, NAT, S3 endpoint, flow logs, database NACL, WAF, access-log bucket, KMS; plan (PR comment), apply and destroy workflows |
| 4 | `feature/cluster` | Private EKS 1.36, access entries, pinned add-ons, Pod Identity, Graviton system node group (2 nodes) |
| 4b | `feature/karpenter` | Karpenter AWS side: node role and access entry, controller Pod Identity, interruption queue and EventBridge rules |
| 5 | `feature/argocd` | ArgoCD (pinned Helm chart, system nodes) and the root Application (off until the gitops repo has its root chart). Applied from an operator machine over the VPN with `scripts/argocd.sh` |

The API endpoint is private, so the ArgoCD install cannot run from a GitHub-hosted runner. Client VPN, a separate
project, gives operators `kubectl` access, and the ArgoCD root is applied from an operator machine over it
(ADR 19). The plan, apply and destroy workflows leave that root out.
The upgrade to the next Kubernetes version is its own follow-up project.

## eks-platform-gitops (next)

Platform services in waves, Kyverno policies, tenant and app charts, tenant registry, ApplicationSets.

Admin access to ArgoCD comes with it: the AWS Load Balancer Controller, ExternalDNS and External Secrets in the
gitops repo, their Pod Identity roles and the ACM certificate in this repo, then the internal ALB at
`argocd.lab.shravanbotuku.dev` over the VPN and GitHub login through Dex.

## eks-platform-infra (back, after gitops)

| Step | Branch | What |
|---|---|---|
| 6 | `feature/service-registries` | ECR repository and GitHub push role per service |
| 7 | `feature/dns` | Route 53 zone and wildcard certificate, kept between rebuilds |
| 8 | `feature/addon-roles` | Pod Identity roles for the load balancer controller, ExternalDNS (only with a DNS zone) and External Secrets |
| 9 | `feature/argocd-login` | GitHub login through Dex, Application health check, the domain passed to gitops from the DNS zone |
| 10 | `feature/database` | PostgreSQL for loan-review: private, IAM sign-in with one role per service (`api`, `audit`), administrator access over the VPN. About $0.021 an hour |

The service repos then get their build-and-push workflows, and loan-review `api` and `audit` move from in-memory data
to PostgreSQL. All of this is written before the platform is rebuilt, so one rebuild covers everything. At the rebuild
the platform comes up first, then the applications with in-memory data, then the database is switched on, so a failure
points at one layer.

## Application repositories (written)

Six service repos and two deploy repos for loan-portal and loan-review, each service with its own image pipeline.

## Finish

Operations scripts, runbooks, failure test, README and diagrams in each repo, measured results; tag v1.0.0.
Every live session ends with teardown and `teardown-check.sh`.
