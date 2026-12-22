# Tests for the dns-zone module. They plan against a fake AWS provider, so they
# need no AWS account. Run them with:
#   terraform init -backend=false
#   terraform test

mock_provider "aws" {}

variables {
  name_prefix = "test"
  zone_name   = "lab.example.com"
}

run "one_wildcard_certificate_covers_the_zone" {
  command = plan

  assert {
    condition     = aws_acm_certificate.wildcard.domain_name == "*.lab.example.com" && contains(aws_acm_certificate.wildcard.subject_alternative_names, "lab.example.com")
    error_message = "The certificate must cover the zone and every host directly under it."
  }

  assert {
    condition     = aws_acm_certificate.wildcard.validation_method == "DNS"
    error_message = "DNS validation renews by itself; email validation does not."
  }
}

run "only_amazon_may_issue_certificates" {
  command = plan

  assert {
    condition     = aws_route53_record.certificate_authority.type == "CAA" && one(aws_route53_record.certificate_authority.records) == "0 issue \"amazon.com\""
    error_message = "The CAA record must allow Amazon and nobody else."
  }
}

run "a_destroy_never_drops_records_silently" {
  command = plan

  assert {
    condition     = aws_route53_zone.platform.force_destroy == false
    error_message = "The zone must refuse to be destroyed while it still holds records."
  }
}

run "rejects_the_whole_domain" {
  command = plan

  variables {
    zone_name = "example.com"
  }

  expect_failures = [var.zone_name]
}
