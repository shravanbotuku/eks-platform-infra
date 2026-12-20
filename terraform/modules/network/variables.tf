variable "name" {
  description = "Name of the platform instance, e.g. \"platform-dev\". Also the EKS cluster name, used in subnet tags."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC address range. Must not overlap with other environments, so they can be connected later."
  type        = string
}

variable "azs" {
  description = "Availability zones, one subnet of each tier per zone."
  type        = list(string)
}

variable "public_subnets" {
  description = "Public subnets, one per zone. Only load balancers and NAT gateways live here."
  type        = list(string)
}

variable "private_subnets" {
  description = "Private subnets, one per zone. Nodes and pods; every pod gets an IP from here, so they are large."
  type        = list(string)
}

variable "database_subnets" {
  description = "Isolated database subnets, one per zone. No route to the internet."
  type        = list(string)
}

variable "one_nat_per_az" {
  description = "true: one NAT gateway per zone (survives a zone failure). false: one shared NAT gateway (cheaper)."
  type        = bool
}

variable "enable_interface_endpoints" {
  description = "Create interface endpoints (ECR, STS, EC2, SQS, CloudWatch Logs) so that traffic to AWS skips the NAT. Billed per zone per hour."
  type        = bool
}

variable "flow_log_retention_days" {
  description = "Days to keep VPC flow logs."
  type        = number
}

variable "database_port" {
  description = "Port the database subnets accept from the private subnets (5432 for PostgreSQL)."
  type        = number
}

variable "enable_waf" {
  description = "Create the WAF web ACL for the external load balancer."
  type        = bool
}

variable "waf_rate_limit" {
  description = "Requests per client IP per 5 minutes before the WAF blocks that IP."
  type        = number
}

variable "alb_log_retention_days" {
  description = "Days to keep load balancer access logs."
  type        = number
}
