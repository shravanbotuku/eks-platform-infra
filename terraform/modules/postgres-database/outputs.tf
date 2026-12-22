output "instance_name" {
  description = "Name of the RDS instance."
  value       = aws_db_instance.application.identifier
}

output "database_name" {
  description = "Name of the database inside PostgreSQL."
  value       = local.database_name
}

output "address" {
  description = "Host name to connect to. It works only inside the VPC and over the VPN."
  value       = aws_db_instance.application.address
}

output "admin_secret_name" {
  description = "Secrets Manager entry of the administrator login. The name only, never the password."
  value       = aws_secretsmanager_secret.admin.name
}

output "service_role_names" {
  description = "IAM role of each service."
  value       = { for service, role in aws_iam_role.service : service => role.name }
}
