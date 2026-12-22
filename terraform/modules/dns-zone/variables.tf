variable "name_prefix" {
  description = "Name of the platform instance, e.g. \"platform-dev\". Used in the certificate's Name tag."
  type        = string
}

variable "zone_name" {
  description = "Sub-domain the platform publishes its names in, e.g. \"lab.example.com\". Must be a sub-domain, not the whole domain."
  type        = string

  # At least three labels: ExternalDNS can edit every record in this zone, so it
  # must never be the domain that holds the website or mail records.
  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.){2,}[a-z]{2,}$", var.zone_name))
    error_message = "zone_name must be a lower-case sub-domain such as \"lab.example.com\", not the domain itself."
  }
}
