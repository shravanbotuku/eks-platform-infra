# Tests for the addon-roles module. They plan against a fake AWS provider, so they
# need no AWS account. Run them with:
#   terraform init -backend=false
#   terraform test

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111111111111"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  cluster_name = "test"
  secrets_path = "platform/test"
  dns_zone_arn = "arn:aws:route53:::hostedzone/Z0123456789TEST"
}

run "each_addon_is_bound_to_its_own_service_account" {
  command = plan

  # The names the gitops repository uses. Change both sides together.
  assert {
    condition = {
      for addon, link in aws_eks_pod_identity_association.addon : addon => "${link.namespace}/${link.service_account}"
      } == {
      aws-load-balancer-controller = "kube-system/aws-load-balancer-controller"
      external-dns                 = "external-dns/external-dns"
      external-secrets             = "external-secrets/external-secrets"
    }
    error_message = "Every add-on needs an association with the service account the gitops repository creates."
  }
}

run "without_a_zone_there_is_no_external_dns_role" {
  command = plan

  variables {
    dns_zone_arn = null
  }

  assert {
    condition     = toset(keys(aws_iam_role.addon)) == toset(["aws-load-balancer-controller", "external-secrets"])
    error_message = "An environment without a zone must still plan, with no ExternalDNS role."
  }
}

run "external_dns_edits_one_zone_only" {
  command = plan

  assert {
    condition = alltrue([
      for rule in data.aws_iam_policy_document.external_dns[0].statement :
      toset(rule.resources) == toset([var.dns_zone_arn]) if contains(rule.actions, "route53:ChangeResourceRecordSets")
    ])
    error_message = "ExternalDNS may change records only in the environment's own zone."
  }
}

run "external_secrets_reads_one_environment_only" {
  command = plan

  assert {
    condition     = toset(data.aws_iam_policy_document.external_secrets.statement[0].resources) == toset(["arn:aws:secretsmanager:us-east-1:111111111111:secret:platform/test/*"])
    error_message = "External Secrets may read only secrets under the environment's path."
  }

  assert {
    condition     = toset(data.aws_iam_policy_document.external_secrets.statement[0].actions) == toset(["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"])
    error_message = "External Secrets must stay read-only."
  }
}

run "rejects_a_wildcard_secrets_path" {
  command = plan

  variables {
    secrets_path = "platform/*"
  }

  expect_failures = [var.secrets_path]
}

run "rejects_all_zones" {
  command = plan

  variables {
    dns_zone_arn = "arn:aws:route53:::hostedzone/*"
  }

  expect_failures = [var.dns_zone_arn]
}
