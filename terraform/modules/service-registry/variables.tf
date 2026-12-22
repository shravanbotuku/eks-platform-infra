variable "name_prefix" {
  description = "Prefix for the push role names, e.g. \"platform\"."
  type        = string
}

variable "github_oidc_provider_arn" {
  description = "ARN of the account's GitHub OIDC provider (created by the bootstrap root)."
  type        = string
}

variable "services" {
  description = <<-EOT
    One entry per service. The key is the ECR repository name, the same as the service
    repository name, e.g. "loan-portal-web".
    github_repository is the repository allowed to push, written as GitHub puts it in
    the token subject with immutable IDs: "owner@owner-id/name@repo-id".
  EOT
  type = map(object({
    github_repository = string
  }))

  validation {
    condition     = alltrue([for k in keys(var.services) : can(regex("^[a-z0-9]+(-[a-z0-9]+)+$", k))])
    error_message = "Each key must be the service repository name, \"<app>-<service>\" in lower case, e.g. \"loan-portal-web\"."
  }

  validation {
    condition     = alltrue([for s in values(var.services) : can(regex("^[A-Za-z0-9_.-]+@[0-9]+/[A-Za-z0-9_.-]+@[0-9]+$", s.github_repository))])
    error_message = "github_repository must be \"owner@owner-id/name@repo-id\", the immutable subject format."
  }

  # The ECR repository is named after the service repository that pushes to it.
  validation {
    condition = alltrue([
      for k, s in var.services : k == try(regex("/([^@]+)@", s.github_repository)[0], "")
    ])
    error_message = "Each key must equal the name of its github_repository, e.g. \"loan-portal-web\" for \"owner@1/loan-portal-web@2\"."
  }
}

variable "releases_to_keep" {
  description = "How many releases (git-<commit> tags) each repository keeps. Older ones are deleted, so storage stays small."
  type        = number

  validation {
    condition     = var.releases_to_keep >= 1
    error_message = "Keep at least one release."
  }
}

variable "force_delete" {
  description = "Let Terraform delete a repository that still holds images. false protects the images when someone destroys the root."
  type        = bool
}
