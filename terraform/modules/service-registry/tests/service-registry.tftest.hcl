# Tests for the service-registry module. They plan against a fake AWS provider, so
# they need no AWS account. Run them with:
#   terraform init -backend=false
#   terraform test

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  name_prefix              = "test"
  github_oidc_provider_arn = "arn:aws:iam::111111111111:oidc-provider/token.actions.githubusercontent.com"
  services = {
    "app-one-web" = { github_repository = "owner@1/app-one-web@11" }
    "app-two-api" = { github_repository = "owner@1/app-two-api@22" }
  }
  releases_to_keep = 10
  force_delete     = false
}

run "repositories_are_immutable_scanned_and_encrypted" {
  command = plan

  assert {
    condition     = length(aws_ecr_repository.service) == 2
    error_message = "One repository per service."
  }

  assert {
    condition     = alltrue([for r in aws_ecr_repository.service : r.image_tag_mutability == "IMMUTABLE"])
    error_message = "Tags must be immutable."
  }

  assert {
    condition     = alltrue([for r in aws_ecr_repository.service : r.image_scanning_configuration[0].scan_on_push])
    error_message = "Every push must be scanned."
  }

  assert {
    condition     = alltrue([for r in aws_ecr_repository.service : r.encryption_configuration[0].encryption_type == "KMS"])
    error_message = "Repositories must be encrypted with KMS."
  }

}

run "lifecycle_counts_releases_not_single_images" {
  command = plan

  assert {
    condition     = jsondecode(aws_ecr_lifecycle_policy.service["app-one-web"].policy).rules[0].selection.countNumber == 10 && jsondecode(aws_ecr_lifecycle_policy.service["app-one-web"].policy).rules[0].selection.tagPatternList == ["git-*"]
    error_message = "Rule 1 must keep the configured number of release tags."
  }

  assert {
    condition     = jsondecode(aws_ecr_lifecycle_policy.service["app-one-web"].policy).rules[1].selection.tagStatus == "untagged"
    error_message = "Rule 2 must clear only untagged images."
  }
}

run "each_push_role_trusts_only_its_own_repository_on_main" {
  command = plan

  assert {
    condition     = aws_iam_role.push["app-one-web"].name == "test-ecr-push-app-one-web"
    error_message = "Role names are the prefix, the purpose and the service name."
  }

  assert {
    condition = one([
      for c in data.aws_iam_policy_document.push_trust["app-one-web"].statement[0].condition :
      one(c.values) if c.variable == "token.actions.githubusercontent.com:sub"
    ]) == "repo:owner@1/app-one-web@11:ref:refs/heads/main"
    error_message = "The trust must match only this repository's main branch."
  }

  assert {
    condition = one([
      for c in data.aws_iam_policy_document.push_trust["app-one-web"].statement[0].condition :
      c.test if c.variable == "token.actions.githubusercontent.com:sub"
    ]) == "StringEquals"
    error_message = "The subject must be an exact match, not a wildcard."
  }
}

run "push_policy_never_grants_delete" {
  command = plan

  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.push["app-two-api"].statement :
      alltrue([for a in s.actions : !strcontains(a, "Delete")])
    ])
    error_message = "A push role must not delete images or repositories."
  }
}

run "rejects_a_repository_name_with_a_slash" {
  command = plan

  variables {
    services = { "app-one/web" = { github_repository = "owner@1/app-one-web@11" } }
  }

  expect_failures = [var.services]
}

run "rejects_a_subject_without_immutable_ids" {
  command = plan

  variables {
    services = { "app-one-web" = { github_repository = "owner/app-one-web" } }
  }

  expect_failures = [var.services]
}

run "rejects_a_repository_name_that_differs_from_the_service_repository" {
  command = plan

  variables {
    services = { "app-one-api" = { github_repository = "owner@1/app-one-web@11" } }
  }

  expect_failures = [var.services]
}
