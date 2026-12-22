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
  description = "Environment that owns the registry. Only dev: see the README."
  type        = string

  # Repository names are account-wide and images are promoted from dev to prod by
  # digest, so the lab account has exactly one registry. With one account per
  # environment, this root would move to a shared tooling account instead.
  validation {
    condition     = var.environment == "dev"
    error_message = "The registry is account-wide and owned by dev in this single-account lab. Do not apply it for qa or prod."
  }
}

variable "services" {
  description = "ECR repository name (the service repository name, e.g. \"loan-portal-web\") to the GitHub repository allowed to push, in the immutable subject format."
  type = map(object({
    github_repository = string
  }))
}

variable "releases_to_keep" {
  description = "How many releases (git-<commit> tags) each repository keeps."
  type        = number
}

variable "force_delete" {
  description = "Let a destroy delete repositories that still hold images."
  type        = bool
}
