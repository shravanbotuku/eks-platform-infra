# AWS permissions for the add-ons that ArgoCD installs from the gitops repository.
# Each add-on gets its own role, bound to its Kubernetes service account with EKS
# Pod Identity, so no AWS key is stored in the cluster.
#
# The namespace and service account must match the add-on's values in the gitops
# repository. If they differ, the pod starts but gets no AWS access.

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  partition  = data.aws_partition.current.partition

  # Needed in every environment.
  required_addons = {
    aws-load-balancer-controller = {
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
      # Published by the controller project for v3.8.0, copied unchanged (see README.md).
      policy = file("${path.module}/policies/aws-load-balancer-controller.json")
    }
    external-secrets = {
      namespace       = "external-secrets"
      service_account = "external-secrets"
      policy          = data.aws_iam_policy_document.external_secrets.json
    }
  }

  # Only with a DNS zone. Without one there are no records to write, so no role.
  dns_addons = var.dns_zone_arn == null ? {} : {
    external-dns = {
      namespace       = "external-dns"
      service_account = "external-dns"
      policy          = one(data.aws_iam_policy_document.external_dns[*].json)
    }
  }

  addons = merge(local.required_addons, local.dns_addons)
}

data "aws_iam_policy_document" "addon_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "addon" {
  for_each = local.addons

  name               = "${var.cluster_name}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.addon_trust.json
}

resource "aws_iam_role_policy" "addon" {
  for_each = local.addons

  name   = each.key
  role   = aws_iam_role.addon[each.key].id
  policy = each.value.policy
}

resource "aws_eks_pod_identity_association" "addon" {
  for_each = local.addons

  cluster_name    = var.cluster_name
  namespace       = each.value.namespace
  service_account = each.value.service_account
  role_arn        = aws_iam_role.addon[each.key].arn
}

# External Secrets: read this environment's secrets, nothing else. It cannot list,
# create or change secrets.
data "aws_iam_policy_document" "external_secrets" {
  statement {
    sid       = "ReadEnvironmentSecrets"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = ["arn:${local.partition}:secretsmanager:${local.region}:${local.account_id}:secret:${var.secrets_path}/*"]
  }
}

# ExternalDNS: read and change records in the environment's own zone only.
data "aws_iam_policy_document" "external_dns" {
  count = var.dns_zone_arn == null ? 0 : 1

  statement {
    sid       = "EditOwnZone"
    actions   = ["route53:ChangeResourceRecordSets", "route53:ListResourceRecordSets"]
    resources = [var.dns_zone_arn]
  }

  statement {
    sid       = "FindZone"
    actions   = ["route53:ListHostedZones"]
    resources = ["*"] # ListHostedZones does not support a resource
  }
}
