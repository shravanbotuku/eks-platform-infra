output "instance_name" {
  description = "Name of the RDS instance."
  value       = module.loan_review_database.instance_name
}

output "database_name" {
  description = "Name of the database inside PostgreSQL."
  value       = module.loan_review_database.database_name
}

output "address" {
  description = "Host name to connect to. It works only inside the VPC and over the VPN."
  value       = module.loan_review_database.address
}

output "admin_secret_name" {
  description = "Secrets Manager entry of the administrator login. The name only, never the password."
  value       = module.loan_review_database.admin_secret_name
}

output "service_role_names" {
  description = "IAM role of each service."
  value       = module.loan_review_database.service_role_names
}
