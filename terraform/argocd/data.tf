# Like the cluster root, this one finds what it needs by name, not from another
# root's state. If the cluster root has not been applied, the lookups below fail
# with a clear "not found" before anything is installed.

locals {
  name_prefix = "${var.project}-${var.environment}" # same name as the VPC and the cluster
}

data "aws_eks_cluster" "platform" {
  name = local.name_prefix
}

data "aws_vpc" "platform" {
  tags = { Name = local.name_prefix }
}

data "aws_iam_role" "karpenter_node" {
  name = "${local.name_prefix}-karpenter-node"
}

data "aws_sqs_queue" "karpenter_interruption" {
  name = "${local.name_prefix}-karpenter-interruption"
}

# The subnets the load balancers sit in, found by their Tier tag. Their ranges go
# to the gitops repo, which lets only these ranges reach each edge service's port.
# The private subnets are never passed: the pods live there too, so allowing them
# would allow every pod.
data "aws_subnets" "public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.platform.id]
  }

  tags = { Tier = "public" }

  # An empty list would make the gitops edge rule accept any source, so a missing
  # or renamed tag must stop the plan instead of silently opening the rule.
  lifecycle {
    postcondition {
      condition     = length(self.ids) > 0
      error_message = "No subnet with Tier = public in the VPC. Apply the network root first, or check the subnet tags."
    }
  }
}

data "aws_subnets" "internal_lb" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.platform.id]
  }

  tags = { Tier = "internal-lb" }

  # An empty list would make the gitops edge rule accept any source, so a missing
  # or renamed tag must stop the plan instead of silently opening the rule.
  lifecycle {
    postcondition {
      condition     = length(self.ids) > 0
      error_message = "No subnet with Tier = internal-lb in the VPC. Apply the network root first, or check the subnet tags."
    }
  }
}

data "aws_subnet" "load_balancer" {
  for_each = toset(concat(data.aws_subnets.public.ids, data.aws_subnets.internal_lb.ids))

  id = each.value
}
