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
  description = "Environment this database belongs to."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "environment must be dev, qa or prod."
  }
}

variable "admin_password_version" {
  description = "Raise it by one to give the administrator a new password."
  type        = number
}

variable "postgres_major_version" {
  description = "PostgreSQL major version. AWS installs its default minor version and keeps it patched."
  type        = string
}

variable "instance_class" {
  description = "Database server size."
  type        = string
}

variable "storage_gb" {
  description = "Disk size. 20 is the smallest gp3 disk."
  type        = number
}

variable "multi_az" {
  description = "Keep a standby copy in a second zone. Doubles the price."
  type        = bool
}

variable "backup_retention_days" {
  description = "How many days of automatic backups to keep."
  type        = number
}

variable "log_retention_days" {
  description = "How long PostgreSQL logs stay in CloudWatch."
  type        = number
}

variable "protect_from_deletion" {
  description = "Refuse a destroy, and take a final snapshot. Off only where the data may be thrown away."
  type        = bool
}

variable "vpn_security_group_name" {
  description = "Security group of the Client VPN, so database administrators can connect from their own machine. null: no access over the VPN."
  type        = string
}
