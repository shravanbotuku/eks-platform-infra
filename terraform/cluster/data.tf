# The cluster finds what it needs by name, not from the network layer's state,
# so each layer can be planned on its own and no bucket name is needed here.

locals {
  name_prefix = "${var.project}-${var.environment}" # same name as the VPC
}

data "aws_vpc" "platform" {
  tags = { Name = local.name_prefix }
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.platform.id]
  }

  filter {
    name   = "tag:Name"
    values = ["${local.name_prefix}-private-*"]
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
  # The full role ARN, path included (.../role/aws-reserved/sso.amazonaws.com/...).
  # EKS checks that a role exists at the ARN it is given, so a path-less ARN is
  # rejected as an invalid principal. (A first apply failed on exactly this.)
  admin_role_arns = tolist(data.aws_iam_roles.admin.arns)
}
