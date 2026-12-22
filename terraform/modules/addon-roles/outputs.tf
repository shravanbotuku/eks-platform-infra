output "role_arns" {
  description = "Role of each add-on, by add-on name."
  value       = { for addon, role in aws_iam_role.addon : addon => role.arn }
}
