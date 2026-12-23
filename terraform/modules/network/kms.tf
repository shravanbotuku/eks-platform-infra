data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_partition" "current" {}

# One customer-managed key for the network layer (flow logs, security alerts). The cluster has its own
# key in the eks-cluster module. Rotated every year automatically.
resource "aws_kms_key" "network" {
  description             = "${var.name_prefix} network key"
  enable_key_rotation     = true
  deletion_window_in_days = 7 # the lab is torn down often; production would use 30
  policy                  = data.aws_iam_policy_document.network.json
}

resource "aws_kms_alias" "network" {
  name          = "alias/${var.name_prefix}-network"
  target_key_id = aws_kms_key.network.key_id
}

data "aws_iam_policy_document" "network" {
  # The account manages the key, and IAM policies decide who may use it.
  statement {
    sid       = "AccountAdministers"
    actions   = ["kms:*"]
    resources = ["*"] # in a key policy, "*" means this key

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }

  # CloudWatch Logs may use the key, but only for log groups of this account and region.
  statement {
    sid       = "CloudWatchLogsUse"
    actions   = ["kms:Encrypt*", "kms:Decrypt*", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:Describe*"]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["logs.${data.aws_region.current.region}.amazonaws.com"]
    }

    condition {
      test     = "ArnLike"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values   = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:*"]
    }
  }

  # CloudWatch alarms of this account may write to the encrypted alert topic.
  statement {
    sid       = "CloudWatchAlarmsUse"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey*"]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}
