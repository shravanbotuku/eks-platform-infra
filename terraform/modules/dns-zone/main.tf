# The DNS zone the platform publishes its names in, and one certificate for all of them.
# ExternalDNS writes the application records later; Terraform writes only the two below.

resource "aws_route53_zone" "platform" {
  name    = var.zone_name
  comment = "Names of ${var.name_prefix}, written by ExternalDNS"

  # A destroy stops if records are left, so nothing ExternalDNS made is lost silently.
  force_destroy = false
}

# Only Amazon may issue certificates for names in this zone. Without this record,
# the parent domain's own rule would apply and could block Amazon.
resource "aws_route53_record" "certificate_authority" {
  zone_id = aws_route53_zone.platform.zone_id
  name    = var.zone_name
  type    = "CAA"
  ttl     = 3600
  records = ["0 issue \"amazon.com\""]
}

# One wildcard covers every host: argocd, grafana, loan-portal, loan-review. The load
# balancer controller finds it by host name, so no ARN goes into the gitops repo.
resource "aws_acm_certificate" "wildcard" {
  domain_name               = "*.${var.zone_name}"
  subject_alternative_names = [var.zone_name]
  validation_method         = "DNS"

  tags = { Name = "${var.name_prefix}-wildcard" }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [aws_route53_record.certificate_authority]
}

locals {
  # ACM asks for the same record for "*.zone" and "zone", so one record proves both.
  certificate_validation = tolist(aws_acm_certificate.wildcard.domain_validation_options)[0]
}

# Proves to ACM that we own the zone, and renews the certificate every year. There is no
# aws_acm_certificate_validation resource on purpose: it would wait until the zone is
# delegated, which is a manual step done after this apply (see terraform/dns/README.md).
resource "aws_route53_record" "certificate_validation" {
  zone_id = aws_route53_zone.platform.zone_id
  name    = local.certificate_validation.resource_record_name
  type    = local.certificate_validation.resource_record_type
  ttl     = 300
  records = [local.certificate_validation.resource_record_value]
}
