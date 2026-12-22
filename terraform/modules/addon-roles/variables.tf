variable "cluster_name" {
  description = "Cluster the add-ons run in. Also the prefix of every role name."
  type        = string
}

variable "secrets_path" {
  description = "Secrets Manager path External Secrets may read, for example platform/dev. No slash at the end."
  type        = string

  validation {
    # Two parts at least, no wildcard: one environment must not read another's secrets.
    condition     = can(regex("^[a-z0-9-]+(/[a-z0-9-]+)+$", var.secrets_path))
    error_message = "secrets_path must look like <project>/<environment>, without wildcards or a slash at the end."
  }
}

variable "dns_zone_arn" {
  description = "ARN of the Route 53 zone ExternalDNS may edit. null when the environment has no zone: no ExternalDNS role is created."
  type        = string

  validation {
    condition     = var.dns_zone_arn == null || can(regex("^arn:[a-z-]+:route53:::hostedzone/[A-Z0-9]+$", var.dns_zone_arn))
    error_message = "dns_zone_arn must be the ARN of one hosted zone, or null."
  }
}
