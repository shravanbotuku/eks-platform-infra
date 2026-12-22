output "node_role_name" {
  description = "Role for Karpenter-created nodes. Set it as `role` in the EC2NodeClass."
  value       = aws_iam_role.node.name
}

output "node_role_arn" {
  description = "ARN of the role for Karpenter-created nodes."
  value       = aws_iam_role.node.arn
}

output "controller_role_arn" {
  description = "Role of the Karpenter controller pod (bound by Pod Identity)."
  value       = aws_iam_role.controller.arn
}

output "interruption_queue_name" {
  description = "Queue name. Set it as `settings.interruptionQueue` in the Karpenter chart."
  value       = aws_sqs_queue.interruption_queue.name
}

output "interruption_queue_arn" {
  description = "Queue ARN."
  value       = aws_sqs_queue.interruption_queue.arn
}
