output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.platform.id
}

output "vpc_cidr" {
  description = "VPC address range."
  value       = aws_vpc.platform.cidr_block
}

output "public_subnet_ids" {
  description = "Public subnets (load balancers, NAT)."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "Private subnets (nodes and pods)."
  value       = aws_subnet.private[*].id
}

output "internal_lb_subnet_ids" {
  description = "Internal load balancer subnets."
  value       = aws_subnet.internal_lb[*].id
}

output "database_subnet_ids" {
  description = "Isolated database subnets."
  value       = aws_subnet.database[*].id
}

output "database_subnet_group_name" {
  description = "RDS subnet group over the database subnets."
  value       = aws_db_subnet_group.database.name
}

output "nat_public_ips" {
  description = "Public IPs of the NAT gateways (outbound traffic of the platform)."
  value       = aws_eip.nat[*].public_ip
}

output "kms_key_arn" {
  description = "KMS key of the network layer, used for the flow logs."
  value       = aws_kms_key.network.arn
}

output "waf_web_acl_arn" {
  description = "WAF web ACL for the external load balancer (null when WAF is off)."
  value       = var.enable_waf ? aws_wafv2_web_acl.external[0].arn : null
}

output "alb_logs_bucket" {
  description = "Bucket for load balancer access logs."
  value       = aws_s3_bucket.alb_logs.bucket
}
