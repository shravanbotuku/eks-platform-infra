# The cluster layer finds the VPC and subnets by their tags, not from this state,
# so the layers stay independent. These outputs are for people and for checks.

output "vpc_id" {
  description = "VPC ID."
  value       = module.network.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnets."
  value       = module.network.private_subnet_ids
}

output "public_subnet_ids" {
  description = "Public subnets."
  value       = module.network.public_subnet_ids
}

output "internal_lb_subnet_ids" {
  description = "Internal load balancer subnets."
  value       = module.network.internal_lb_subnet_ids
}

output "database_subnet_ids" {
  description = "Database subnets."
  value       = module.network.database_subnet_ids
}

output "nat_public_ips" {
  description = "Outbound IPs of the platform."
  value       = module.network.nat_public_ips
}

output "kms_key_arn" {
  description = "KMS key of the network layer."
  value       = module.network.kms_key_arn
}

output "waf_web_acl_arn" {
  description = "WAF web ACL for the external load balancer."
  value       = module.network.waf_web_acl_arn
}

output "alb_logs_bucket" {
  description = "Load balancer access-log bucket."
  value       = module.network.alb_logs_bucket
}
