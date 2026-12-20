# The cluster finds what it needs by name, not from the network layer's state,
# so each layer can be planned on its own and no bucket name is needed here.

locals {
  name = "${var.project}-${var.environment}" # same name as the VPC
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

data "aws_vpc" "this" {
  tags = { Name = local.name }
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.this.id]
  }

  filter {
    name   = "tag:Name"
    values = ["${local.name}-private-*"]
  }
}

# The role IAM Identity Center creates for the admin permission set. Its name
# ends in a random suffix, so it is looked up instead of written down, which
# also keeps the account ID out of Git.
data "aws_iam_roles" "admin" {
  name_regex  = "^AWSReservedSSO_${var.admin_permission_set}_[0-9a-f]+$"
  path_prefix = "/aws-reserved/sso.amazonaws.com/"

  lifecycle {
    postcondition {
      condition     = length(self.names) == 1
      error_message = "Expected exactly one IAM Identity Center role for the admin permission set."
    }
  }
}

locals {
  # Access entries for Identity Center roles take the ARN without its path.
  admin_role_arns = [
    for role in data.aws_iam_roles.admin.names :
    "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${role}"
  ]
}
