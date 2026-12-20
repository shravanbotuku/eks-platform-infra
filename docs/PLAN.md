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
| 4 | `feature/cluster` | EKS, access entries, add-ons, Pod Identity, Graviton system node group, Karpenter AWS side |
| 5 | `feature/argocd` | ArgoCD and the root Application (points at the gitops repo) |

## eks-platform-gitops (next)

Platform services in waves, Kyverno policies, tenant and app charts, tenant registry, ApplicationSets.

## eks-platform-infra (back, after gitops)

| Step | Branch | What |
|---|---|---|
| 6 | `feature/tenants` | Tenant root: per-app ECR, IAM, Pod Identity, secrets path, RDS, team access entries |

## eks-platform-apps (last)

storefront, catalog-api, status-board; image pipeline; promotion flow.

## Finish

Operations scripts, runbooks, failure test, README and diagrams in each repo, measured results; tag v1.0.0.
Every live session ends with teardown and `teardown-check.sh`.
