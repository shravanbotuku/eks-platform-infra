variable "name_prefix" {
  description = "Start of every resource name, for example platform-dev."
  type        = string
}

variable "application" {
  description = "The application that owns this database, for example loan-review."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}[a-z0-9]$", var.application))
    error_message = "application must be lower-case letters, digits and hyphens."
  }
}

variable "services" {
  description = "Services of the application that use the database. Each gets an IAM role that signs in as the PostgreSQL user of the same name."
  type        = set(string)

  validation {
    condition     = length(var.services) > 0 && length(setintersection(var.services, ["dba", "platform_admin"])) == 0
    error_message = "Give at least one service. The names dba and platform_admin belong to people, not services."
  }
}

variable "cluster_name" {
  description = "EKS cluster the services run in."
  type        = string
}

variable "secrets_path" {
  description = "Secrets Manager path the administrator login is stored under, for example platform/dev. No slash at the end."
  type        = string
}

variable "admin_password_version" {
  description = "Raise it by one to give the administrator a new password."
  type        = number
}

variable "vpc_id" {
  description = "VPC the database is in."
  type        = string
}

variable "subnet_group_name" {
  description = "RDS subnet group over the isolated database subnets."
  type        = string
}

variable "cluster_security_group_id" {
  description = "Security group on the cluster's nodes and pods, where the services connect from."
  type        = string
}

variable "vpn_security_group_id" {
  description = "Security group of the Client VPN, for database administrators. null: no access over the VPN."
  type        = string
  default     = null
}

variable "postgres_major_version" {
  description = "PostgreSQL major version, 18 or newer. AWS installs its default minor version and keeps it patched."
  type        = string

  validation {
    condition     = can(regex("^(1[89]|[2-9][0-9])$", var.postgres_major_version))
    error_message = "Give only the major version, 18 or newer: the log settings use values older versions refuse."
  }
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

  validation {
    condition     = var.backup_retention_days >= 1 && var.backup_retention_days <= 35
    error_message = "Backups must be on: 1 to 35 days."
  }
}

variable "log_retention_days" {
  description = "How long PostgreSQL logs stay in CloudWatch."
  type        = number
}

variable "protect_from_deletion" {
  description = "Refuse a destroy, and take a final snapshot. Off only where the data may be thrown away."
  type        = bool
}
