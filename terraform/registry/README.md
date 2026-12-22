# registry root

One ECR repository per service, and one GitHub Actions push role per service (ADR 21).

Each ECR repository has the same name as the service repository that pushes to it (main branch only).
Terraform rejects a name that differs.

| ECR repository = service repository |
|---|
| `loan-portal-web` |
| `loan-portal-applications-api` |
| `loan-portal-status-api` |
| `loan-review-api` |
| `loan-review-decision-engine` |
| `loan-review-audit` |

## Why its own root, and dev only

- ECR repository names are account-wide. dev, qa and prod run the same image, promoted by digest, so the
  lab account has one registry. Its state key is `dev/registry.tfstate`; `environment` must be `dev`.
- The registry is kept between rebuilds: tearing down the environments does not delete the images.
  `force_delete = false`, so a destroy stops while a repository still holds images.
- With one account per environment, this root would move to a shared tooling account, and each
  environment account would get pull access to it.

## What each repository gets

- Immutable tags, basic scan on every push, encryption with the AWS-managed ECR key.
- Lifecycle rules that keep the newest `releases_to_keep` releases (tags `git-<commit>`) and clear leftover untagged images.

## What each push role can do

- Trust: only a GitHub Actions token whose subject is exactly
  `repo:<owner>@<owner-id>/<repo>@<repo-id>:ref:refs/heads/main`. Pull requests, other branches, tags
  and forks get a different subject. The owner and repository IDs are public; they stop a deleted and
  re-created repository with the same name from inheriting the trust.
- Permissions: `ecr:GetAuthorizationToken` (it has no resource), then push, read back and read scan
  results on its own repository only. No delete.

Nodes pull with their node roles (`AmazonEC2ContainerRegistryPullOnly`), so nothing here grants pull.

## Why one role per service

Least privilege: each pipeline gets only the access its own job needs.

| Pattern | What a compromised service repository can reach |
|---|---|
| Access keys stored in GitHub | Whatever the key allows, until someone rotates it |
| One shared OIDC role | Every repository in the registry |
| One role per team | Every repository of that team |
| **One role per service (used here)** | **Its own repository only** |

- No stored AWS keys: the pipeline exchanges its GitHub OIDC token for short-lived credentials.
- No hand-managed roles: Terraform generates them from `services`. IAM roles are free.
- Limit: someone who can merge to a service repository's `main` can still push a bad image of that one
  service. Protect `main` with required reviews in each service repository; IAM cannot cover this.

## Add a service

1. Create the service repository, named `<app>-<service>` (e.g. `loan-portal-notifications-api`).
2. Get its repository ID (and your owner ID): `gh api repos/<owner>/<repo> --jq '.owner.id, .id'`.
3. Add one line to `services` in `params/dev/terraform.tfvars`:

   ```hcl
   "loan-portal-notifications-api" = { github_repository = "<owner>@<owner-id>/loan-portal-notifications-api@<repo-id>" }
   ```

4. Raise a PR, merge it and apply (below). Terraform adds the ECR repository, its lifecycle rules and its
   push role; the existing ones do not change.
5. Put the new `push_role_arns` value in the service repository's `AWS_PUSH_ROLE_ARN` secret.

A new application is the same, one line per service. Terraform rejects a name that differs from the
repository name, a name without a hyphen, and a repository written without its IDs.

This creates only the registry side. To run the service you also need its build-and-push workflow, its
values files in the application's deploy repository and an entry in the tenant file in the GitOps
repository (a new application needs a new deploy repository and tenant file).

If you reuse this platform, replace the whole `services` list with your own repositories.

## Apply

From the `terraform-apply` workflow, root `registry`, environment `dev`. After the apply, copy each
`push_role_arns` value into its service repository as the Actions secret `AWS_PUSH_ROLE_ARN`. The ARNs
contain the account ID, so they go in secrets, never in files.

## Cost

ECR storage is about $0.10 per GB-month; with 10 small releases per repository this stays well under $1 a
month. Basic scanning, the repositories and the IAM roles are free.
