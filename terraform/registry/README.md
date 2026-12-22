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
- A lifecycle rule that keeps the newest `images_to_keep` images.

## What each push role can do

- Trust: only a GitHub Actions token whose subject is exactly
  `repo:<owner>@<owner-id>/<repo>@<repo-id>:ref:refs/heads/main`. Pull requests, other branches, tags
  and forks get a different subject. The owner and repository IDs are public; they stop a deleted and
  re-created repository with the same name from inheriting the trust.
- Permissions: `ecr:GetAuthorizationToken` (it has no resource), then push, read back and read scan
  results on its own repository only. No delete.

Nodes pull with their node roles (`AmazonEC2ContainerRegistryPullOnly`), so nothing here grants pull.

## Apply

From the `terraform-apply` workflow, root `registry`, environment `dev`. After the apply, copy each
`push_role_arns` value into its service repository as the Actions secret `AWS_PUSH_ROLE_ARN`. The ARNs
contain the account ID, so they go in secrets, never in files.

## Cost

ECR storage is about $0.10 per GB-month; with 10 small images per repository this stays well under $1 a
month. Basic scanning, the repositories and the IAM roles are free.
