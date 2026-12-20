# bootstrap

Applied once per AWS account, by hand, before anything else. It creates what every other root needs:

| Resource | Purpose |
|---|---|
| S3 bucket `platform-<env>-tfstate-<account-id>` | State of every other root, as `<env>/<root>.tfstate`. Versioned, encrypted, HTTPS only, never public, protected from `terraform destroy`. Locking uses a `.tflock` file in the same bucket (no DynamoDB). |
| GitHub OIDC provider | Lets GitHub Actions get short-lived AWS credentials. No access keys are stored anywhere. One per account, so it is created or looked up (`create_github_oidc_provider`). |
| Role `platform-<env>-github-plan` | Pull request plans. Read-only, plus writing the lock file. Only pull requests in this repository can use it. |
| Service-linked role `AWSServiceRoleForEC2Spot` | Lets EC2 launch spot instances, which Karpenter needs. One per account, so it is created only when `create_spot_service_linked_role` is true. |
| Role `platform-<env>-github-apply` | Apply and destroy. Full access, but only jobs in the GitHub environment `<env>`, which allows only `main`. |

Cost: about $0 (a few KB in S3; IAM and OIDC are free).

## Why its state is local

This root creates the bucket that holds all other state, so it cannot keep its own state there before the bucket
exists. Its state stays in a local file. Keep that file safe; if it is lost, the resources still exist and can be
brought back with `terraform import`.

## Use

Log in to the account with an AWS profile, then from this folder (dev shown):

```powershell
$env:AWS_PROFILE = "<profile>"
terraform init
terraform plan  -var-file=params/dev/terraform.tfvars -out=bootstrap.tfplan
terraform apply bootstrap.tfplan
```

`params/qa` and `params/prod` are for separate accounts (one per environment). They are validated but not applied
in this project. To use them, run the same commands in that account in a separate workspace:
`terraform workspace select -or-create qa`, so each account keeps its own local state file. `dev` uses the
default workspace.

## After apply: GitHub settings

Use the outputs (`terraform output`):

1. **Settings, Environments:** create `dev`, allow only the `main` branch (no required reviewer: the pull request
   review is the approval), and add the environment secrets `AWS_APPLY_ROLE_ARN` (output `apply_role_arn`) and `TF_STATE_BUCKET` (output `state_bucket_name`).
2. **Settings, Secrets and variables, Actions, Secrets:** add the repository secrets `AWS_PLAN_ROLE_ARN_DEV` (output `plan_role_arn`)
   and `TF_STATE_BUCKET_DEV`. Pull request plans run outside any environment, so they read these.

## Adding qa or prod

The same code serves every environment; only the account and the secrets differ.

1. In the account of that environment: run the commands above with `params/qa` (or `prod`).
2. In GitHub, create the environment `qa` (main branch only) with the secrets `AWS_APPLY_ROLE_ARN` and `TF_STATE_BUCKET`,
   and add the repository secrets `AWS_PLAN_ROLE_ARN_QA` and `TF_STATE_BUCKET_QA`.
3. Nothing else changes: pull requests now also get a `qa` plan comment, and `terraform-apply` and
   `terraform-destroy` accept `qa`. An environment without these secrets is skipped in plans and
   refused with a clear message in apply and destroy.

Role ARNs and the bucket name contain the account ID, so they live in GitHub secrets, never in Git or in variables:
Actions prints variables in its logs, which are public for this repository, and masks secrets.
