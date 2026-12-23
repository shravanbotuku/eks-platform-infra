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

# The environment's DNS zone is optional, so it is searched for and may be missing,
# the same way the cluster root does it. The zone name is set only in the dns root.
data "aws_route53_zones" "account" {}

data "aws_route53_zone" "account" {
  # The lookup returns null, not an empty list, when the account has no zones.
  for_each = toset(data.aws_route53_zones.account.ids == null ? [] : data.aws_route53_zones.account.ids)

  zone_id = each.value
}

locals {
  # null without a zone; an error if two zones carry the same tags.
  dns_zone_name = one([
    for zone in data.aws_route53_zone.account : trimsuffix(zone.name, ".")
    if lookup(zone.tags, "Project", "") == var.project
    && lookup(zone.tags, "Environment", "") == var.environment
    && lookup(zone.tags, "Layer", "") == "dns"
  ])
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  # The registry root's repositories are in this account and region.
  image_registry = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.region}.${data.aws_partition.current.dns_suffix}"
}

# Created by the network root. If enable_waf is true but the firewall is missing,
# the plan stops here instead of leaving the public load balancer unprotected.
data "aws_wafv2_web_acl" "external" {
  count = var.enable_waf ? 1 : 0

  name  = "${local.name_prefix}-external"
  scope = "REGIONAL"
}

data "aws_s3_bucket" "alb_logs" {
  bucket = "${local.name_prefix}-alb-logs-${data.aws_caller_identity.current.account_id}"
}

# The applications' databases, made by the database root. Searched for by tag, because the
# platform also runs before that root is applied. Apply this root again once a database exists.
data "aws_db_instances" "application" {
  tags = {
    Project     = var.project
    Environment = var.environment
    Layer       = "database"
  }
}

data "aws_db_instance" "application" {
  for_each = toset(data.aws_db_instances.application.instance_identifiers)

  db_instance_identifier = each.value
}

# The database subnets, so the gitops network rules can allow exactly these ranges.
data "aws_subnets" "database" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.platform.id]
  }

  tags = { Tier = "database" }
}

data "aws_subnet" "database" {
  for_each = toset(data.aws_subnets.database.ids)

  id = each.value
}

locals {
  # By application name: the instance platform-dev-loan-review belongs to loan-review.
  databases = {
    for identifier, instance in data.aws_db_instance.application :
    trimprefix(identifier, "${local.name_prefix}-") => {
      host  = instance.address
      port  = instance.port
      name  = instance.db_name
      cidrs = sort([for subnet in data.aws_subnet.database : subnet.cidr_block])
    }
  }
}
