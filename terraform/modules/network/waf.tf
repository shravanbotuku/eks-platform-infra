# Web application firewall for the external load balancer. Terraform creates it;
# the Ingress of the external application attaches it by its ARN.
resource "aws_wafv2_web_acl" "external" {
  count = var.enable_waf ? 1 : 0

  name        = "${var.name}-external"
  description = "Managed rules and a per-IP rate limit for the external load balancer"
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  # Each AWS managed rule group below blocks what it matches.
  dynamic "rule" {
    for_each = {
      AWSManagedRulesCommonRuleSet          = 10 # common web attacks (OWASP top risks)
      AWSManagedRulesKnownBadInputsRuleSet  = 20 # known exploit payloads, including Log4j
      AWSManagedRulesAmazonIpReputationList = 30 # IPs AWS has seen attacking
    }

    content {
      name     = rule.key
      priority = rule.value

      override_action {
        none {}
      }

      statement {
        managed_rule_group_statement {
          vendor_name = "AWS"
          name        = rule.key
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = rule.key
        sampled_requests_enabled   = true
      }
    }
  }

  # Blocks a single IP that sends too many requests.
  rule {
    name     = "rate-limit-per-ip"
    priority = 40

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = var.waf_rate_limit
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-per-ip"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.name}-external"
    sampled_requests_enabled   = true
  }
}
