output "repository_urls" {
  description = "Repository URL per service, for the image reference in the deploy repos."
  value       = { for k, r in aws_ecr_repository.service : k => r.repository_url }
}

output "push_role_arns" {
  description = "Push role ARN per service. Each service repo stores its own as a GitHub secret."
  value       = { for k, r in aws_iam_role.push : k => r.arn }
}
