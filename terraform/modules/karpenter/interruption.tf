# Interruption handling: AWS events about a node (spot reclaim, rebalance advice,
# scheduled maintenance, stop or terminate) go to a queue. Karpenter reads it and
# drains the node before it disappears.

resource "aws_sqs_queue" "interruption_queue" {
  name                      = "${var.cluster_name}-karpenter-interruption"
  message_retention_seconds = 300 # an event older than five minutes is no longer useful
  sqs_managed_sse_enabled   = true
}

data "aws_iam_policy_document" "interruption_queue" {
  # Only EventBridge may put messages in the queue.
  statement {
    sid       = "EventBridgeSends"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.interruption_queue.arn]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com", "sqs.amazonaws.com"]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["sqs:*"]
    resources = [aws_sqs_queue.interruption_queue.arn]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_sqs_queue_policy" "interruption_queue" {
  queue_url = aws_sqs_queue.interruption_queue.url
  policy    = data.aws_iam_policy_document.interruption_queue.json
}

locals {
  # One EventBridge rule per kind of event.
  interruption_events = {
    health             = { source = "aws.health", detail_type = "AWS Health Event" }
    spot_interruption  = { source = "aws.ec2", detail_type = "EC2 Spot Instance Interruption Warning" }
    rebalance          = { source = "aws.ec2", detail_type = "EC2 Instance Rebalance Recommendation" }
    instance_state     = { source = "aws.ec2", detail_type = "EC2 Instance State-change Notification" }
    capacity_reclaimed = { source = "aws.ec2", detail_type = "EC2 Capacity Reservation Instance Interruption Warning" }
  }
}

resource "aws_cloudwatch_event_rule" "interruption" {
  for_each = local.interruption_events

  name        = "${var.cluster_name}-karpenter-${replace(each.key, "_", "-")}"
  description = "Sends ${each.value.detail_type} events to the Karpenter queue of ${var.cluster_name}"

  event_pattern = jsonencode({
    source        = [each.value.source]
    "detail-type" = [each.value.detail_type]
  })
}

resource "aws_cloudwatch_event_target" "interruption" {
  for_each = local.interruption_events

  rule = aws_cloudwatch_event_rule.interruption[each.key].name
  arn  = aws_sqs_queue.interruption_queue.arn
}
