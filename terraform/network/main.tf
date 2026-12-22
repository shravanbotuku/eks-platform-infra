module "network" {
  source = "../modules/network"

  name_prefix = "${var.project}-${var.environment}" # also the EKS cluster name

  vpc_cidr            = var.vpc_cidr
  azs                 = var.azs
  public_subnets      = var.public_subnets
  private_subnets     = var.private_subnets
  internal_lb_subnets = var.internal_lb_subnets
  database_subnets    = var.database_subnets

  one_nat_per_az             = var.one_nat_per_az
  enable_interface_endpoints = var.enable_interface_endpoints
  flow_log_retention_days    = var.flow_log_retention_days
  database_port              = var.database_port

  enable_waf             = var.enable_waf
  waf_rate_limit         = var.waf_rate_limit
  alb_log_retention_days = var.alb_log_retention_days
}
