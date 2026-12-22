# No defaults: every value comes from params/<env>/terraform.tfvars.

variable "region" {
  description = "AWS region."
  type        = string
}

variable "project" {
  description = "Project name, the first part of every resource name."
  type        = string
}

variable "environment" {
  description = "Environment: dev, qa or prod."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "environment must be dev, qa or prod."
  }
}

variable "vpc_cidr" {
  description = "VPC address range. Different for every environment."
  type        = string
}

variable "azs" {
  description = "Availability zones."
  type        = list(string)
}

variable "public_subnets" {
  description = "Public subnets, one per zone."
  type        = list(string)
}

variable "private_subnets" {
  description = "Private subnets, one per zone."
  type        = list(string)
}

variable "internal_lb_subnets" {
  description = "Internal load balancer subnets, one per zone. Nothing else lives there."
  type        = list(string)
}

variable "database_subnets" {
  description = "Database subnets, one per zone."
  type        = list(string)
}

variable "one_nat_per_az" {
  description = "One NAT gateway per zone (true) or one shared (false)."
  type        = bool
}

variable "enable_interface_endpoints" {
  description = "Create interface endpoints for AWS APIs."
  type        = bool
}

variable "flow_log_retention_days" {
  description = "Days to keep VPC flow logs."
  type        = number
}

variable "database_port" {
  description = "Database port allowed into the database subnets."
  type        = number
}

variable "enable_waf" {
  description = "Create the WAF web ACL for the external load balancer."
  type        = bool
}

variable "waf_rate_limit" {
  description = "Requests per client IP per 5 minutes before blocking."
  type        = number
}

variable "alb_log_retention_days" {
  description = "Days to keep load balancer access logs."
  type        = number
}
