output "vpc_id" {
  description = "VPC ID."
  value       = module.vpc.vpc_id
}

output "vpc_cidr" {
  description = "VPC address range."
  value       = module.vpc.vpc_cidr_block
}

output "public_subnet_ids" {
  description = "Public subnets (load balancers, NAT)."
  value       = module.vpc.public_subnets
}

output "private_subnet_ids" {
  description = "Private subnets (nodes, pods, internal load balancer)."
  value       = module.vpc.private_subnets
}

output "database_subnet_ids" {
  description = "Isolated database subnets."
  value       = module.vpc.database_subnets
}

output "database_subnet_group_name" {
  description = "RDS subnet group over the database subnets."
  value       = module.vpc.database_subnet_group_name
}

output "nat_public_ips" {
  description = "Public IPs of the NAT gateways (outbound traffic of the platform)."
  value       = module.vpc.nat_public_ips
}

output "kms_key_arn" {
  description = "Platform KMS key, used by the later layers."
  value       = aws_kms_key.platform.arn
}

output "waf_web_acl_arn" {
  description = "WAF web ACL for the external load balancer (null when WAF is off)."
  value       = var.enable_waf ? aws_wafv2_web_acl.external[0].arn : null
}

output "alb_logs_bucket" {
  description = "Bucket for load balancer access logs."
  value       = aws_s3_bucket.alb_logs.bucket
}
