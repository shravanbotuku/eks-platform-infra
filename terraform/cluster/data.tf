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

# The environment's DNS zone is optional, so it is searched for and may be missing.
# The dns root tags its zone with the project, environment and layer; any other zone
# in the account is ignored. The zone name is therefore set in one place, that root.
data "aws_route53_zones" "account" {}

data "aws_route53_zone" "account" {
  # The lookup returns null, not an empty list, when the account has no zones.
  for_each = toset(data.aws_route53_zones.account.ids == null ? [] : data.aws_route53_zones.account.ids)

  zone_id = each.value
}

locals {
  # null without a zone; an error if two zones carry the same tags.
  dns_zone_arn = one([
    for zone in data.aws_route53_zone.account : zone.arn
    if lookup(zone.tags, "Project", "") == var.project
    && lookup(zone.tags, "Environment", "") == var.environment
    && lookup(zone.tags, "Layer", "") == "dns"
  ])
}
