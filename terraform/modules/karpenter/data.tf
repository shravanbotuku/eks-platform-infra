data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  partition  = data.aws_partition.current.partition

  cluster_arn = "arn:${local.partition}:eks:${local.region}:${local.account_id}:cluster/${var.cluster_name}"

  # Instances, volumes and launch templates that Karpenter creates carry these
  # tags. The controller's permissions to change or delete them are limited to
  # resources that carry them, so it cannot touch other clusters or other EC2.
  cluster_tag = "kubernetes.io/cluster/${var.cluster_name}"
}
