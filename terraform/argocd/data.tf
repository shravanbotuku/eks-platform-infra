# Like the cluster root, this one finds what it needs by name, not from another
# root's state. If the cluster root has not been applied, the lookups below fail
# with a clear "not found" before anything is installed.

locals {
  name = "${var.project}-${var.environment}" # same name as the VPC and the cluster
}

data "aws_eks_cluster" "this" {
  name = local.name
}

data "aws_vpc" "this" {
  tags = { Name = local.name }
}

data "aws_iam_role" "karpenter_node" {
  name = "${local.name}-karpenter-node"
}

data "aws_sqs_queue" "karpenter_interruption" {
  name = local.name
}
