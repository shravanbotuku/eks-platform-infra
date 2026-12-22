# No defaults: every value comes from params/<env>/terraform.tfvars.

variable "region" {
  description = "AWS region. The certificate must be in the same region as the load balancers."
  type        = string
}

variable "project" {
  description = "Project name, the first part of every resource name."
  type        = string
}

variable "environment" {
  description = "Environment that owns this zone."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "environment must be dev, qa or prod."
  }
}

variable "zone_name" {
  description = "Sub-domain this environment publishes its names in. Keep equal to domains.<env> in the gitops repo (root/values.yaml)."
  type        = string
}
