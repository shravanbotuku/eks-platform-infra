variable "name_prefix" {
  description = "Name of the platform instance, e.g. \"platform-dev\". Also the EKS cluster name, used in subnet tags."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC address range. Must not overlap with other environments, so they can be connected later."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid CIDR range."
  }
}

variable "azs" {
  description = "Availability zones, one subnet of each tier per zone."
  type        = list(string)
}

variable "public_subnets" {
  description = "Public subnets, one per zone. Only load balancers and NAT gateways live here."
  type        = list(string)

  validation {
    condition     = length(var.public_subnets) == length(var.azs)
    error_message = "public_subnets needs one range per availability zone."
  }
}

variable "private_subnets" {
  description = "Private subnets, one per zone. Nodes and pods; every pod gets an IP from here, so they are large."
  type        = list(string)

  validation {
    condition     = length(var.private_subnets) == length(var.azs)
    error_message = "private_subnets needs one range per availability zone."
  }
}

variable "internal_lb_subnets" {
  description = "Subnets for the internal load balancer only, one per zone. No nodes or pods, so a rule that allows these ranges allows the load balancer and nothing else. At least /27 (ALB needs 8 free addresses)."
  type        = list(string)

  validation {
    condition     = length(var.internal_lb_subnets) == length(var.azs)
    error_message = "internal_lb_subnets needs one range per availability zone."
  }

  validation {
    condition     = alltrue([for c in var.internal_lb_subnets : can(cidrhost(c, 0)) && tonumber(split("/", c)[1]) <= 27])
    error_message = "Each internal_lb_subnets range must be a valid CIDR of /27 or larger."
  }
}

variable "database_subnets" {
  description = "Isolated database subnets, one per zone. No route to the internet."
  type        = list(string)

  validation {
    condition     = length(var.database_subnets) == length(var.azs)
    error_message = "database_subnets needs one range per availability zone."
  }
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
