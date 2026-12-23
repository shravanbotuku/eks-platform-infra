# Tells a person when someone attacks the public site. The email address is added by hand
# (docs/runbooks/security-alerts.md), so it is never in this public repository or in a plan.
resource "aws_sns_topic" "security_alerts" {
  count = var.enable_waf ? 1 : 0

  name              = "${var.name_prefix}-security-alerts"
  kms_master_key_id = aws_kms_key.network.id
}

# One blocked attempt is normal on the internet. Five in a minute is someone trying.
resource "aws_cloudwatch_metric_alarm" "sql_injection_blocked" {
  count = var.enable_waf ? 1 : 0

  alarm_name        = "${var.name_prefix}-sql-injection-blocked"
  alarm_description = "The firewall blocked 5 or more SQL injection attempts on the public site within a minute."

  namespace   = "AWS/WAFV2"
  metric_name = "BlockedRequests"
  dimensions = {
    WebACL           = aws_wafv2_web_acl.external[0].name
    ManagedRuleGroup = "AWSManagedRulesSQLiRuleSet"
    Region           = data.aws_region.current.region
  }

  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 5
  treat_missing_data  = "notBreaching" # no attacks means no data

  alarm_actions = [aws_sns_topic.security_alerts[0].arn]
  ok_actions    = [aws_sns_topic.security_alerts[0].arn]
}
