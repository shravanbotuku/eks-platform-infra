# Thin wrapper on the community VPC module. This file only sets the choices;
# the module creates the VPC, subnets, route tables, gateways and flow logs.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.9.0"

  name = var.name
  cidr = var.vpc_cidr
  azs  = var.azs

  public_subnets   = var.public_subnets
  private_subnets  = var.private_subnets
  database_subnets = var.database_subnets

  # Nothing gets a public IP by default, not even in the public subnets.
  map_public_ip_on_launch = false

  # Outbound internet for private subnets through NAT.
  enable_nat_gateway     = true
  single_nat_gateway     = !var.one_nat_per_az
  one_nat_gateway_per_az = var.one_nat_per_az

  # Database subnets: own route table with only the local route (no internet),
  # and a subnet group ready for RDS.
  create_database_subnet_route_table     = true
  create_database_internet_gateway_route = false
  create_database_nat_gateway_route      = false
  create_database_subnet_group           = true

  # Database subnets accept only the database port from the private subnets,
  # and answer only to them. Everything else is denied.
  database_dedicated_network_acl = true
  database_inbound_acl_rules = [
    for i, cidr in var.private_subnets : {
      rule_number = 100 + i
      rule_action = "allow"
      from_port   = var.database_port
      to_port     = var.database_port
      protocol    = "tcp"
      cidr_block  = cidr
    }
  ]
  database_outbound_acl_rules = [
    for i, cidr in var.private_subnets : {
      rule_number = 100 + i
      rule_action = "allow"
      from_port   = 1024
      to_port     = 65535
      protocol    = "tcp"
      cidr_block  = cidr
    }
  ]

  enable_dns_hostnames = true
  enable_dns_support   = true

  # The default security group allows nothing, so nothing uses it by accident.
  manage_default_security_group  = true
  default_security_group_ingress = []
  default_security_group_egress  = []

  # Flow logs: every accepted and rejected connection, to an encrypted log group.
  enable_flow_log                                 = true
  create_flow_log_cloudwatch_log_group            = true
  create_flow_log_cloudwatch_iam_role             = true
  flow_log_traffic_type                           = "ALL"
  flow_log_max_aggregation_interval               = 60
  flow_log_cloudwatch_log_group_retention_in_days = var.flow_log_retention_days
  flow_log_cloudwatch_log_group_kms_key_id        = aws_kms_key.platform.arn

  # Tags the AWS Load Balancer Controller and Karpenter look for.
  public_subnet_tags = {
    "kubernetes.io/role/elb" = "1"
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = "1"
    "karpenter.sh/discovery"          = var.name # unique per cluster
  }
  database_subnet_tags = {
    Tier = "database"
  }
}
