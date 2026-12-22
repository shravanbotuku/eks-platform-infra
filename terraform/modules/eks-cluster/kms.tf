data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_partition" "current" {}

locals {
  account_id     = data.aws_caller_identity.current.account_id
  region         = data.aws_region.current.region
  partition      = data.aws_partition.current.partition
  log_group_name = "/aws/eks/${var.cluster_name}/cluster" # EKS always writes to this name
}

# Cluster key: encrypts Kubernetes Secrets in etcd (envelope encryption) and the
# control-plane log group. Its own key, so the cluster can be destroyed and
# rebuilt without touching the network layer's key.
resource "aws_kms_key" "cluster" {
  description             = "${var.cluster_name} EKS secrets and control-plane logs"
  enable_key_rotation     = true
  deletion_window_in_days = 7 # shortest allowed; the lab is torn down often

  policy = data.aws_iam_policy_document.cluster.json
}

resource "aws_kms_alias" "cluster" {
  name          = "alias/${var.cluster_name}-eks"
  target_key_id = aws_kms_key.cluster.key_id
}

data "aws_iam_policy_document" "cluster" {
  # The account manages the key through IAM. The cluster role gets its use
  # through its own IAM policy (iam.tf).
  statement {
    sid       = "AccountAdministers"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
  }

  # CloudWatch Logs may use the key, but only for this cluster's log group.
  statement {
    sid = "LogsUseKeyForClusterLogGroup"
    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:DescribeKey",
    ]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["logs.${local.region}.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}"]
    }
  }
}
