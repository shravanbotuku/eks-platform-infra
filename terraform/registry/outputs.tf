output "repository_urls" {
  description = "Repository URL per service."
  value       = module.service_registry.repository_urls
}

# The ARNs contain the account ID. The apply workflow masks it in logs; copy each
# one into its service repo as the secret AWS_PUSH_ROLE_ARN, never into a file.
output "push_role_arns" {
  description = "Push role ARN per service."
  value       = module.service_registry.push_role_arns
}
