locals {
  instance_name = "${var.name_prefix}-${var.application}"
  database_name = replace(var.application, "-", "_") # a hyphen would need quoting in SQL
}

resource "aws_db_instance" "application" {
  identifier = local.instance_name
  db_name    = local.database_name

  engine                      = "postgres"
  engine_version              = var.postgres_major_version
  auto_minor_version_upgrade  = true
  allow_major_version_upgrade = false
  parameter_group_name        = aws_db_parameter_group.application.name

  instance_class    = var.instance_class
  allocated_storage = var.storage_gb
  storage_type      = "gp3"
  storage_encrypted = true
  kms_key_id        = aws_kms_key.database.arn

  # Write-only: Terraform sends the password to AWS and stores it nowhere, not in the
  # state and not in a saved plan. It is sent again only when the version changes.
  username            = "platform_admin"
  password_wo         = ephemeral.random_password.admin.result
  password_wo_version = var.admin_password_version

  # Services and people sign in with a 15-minute token from IAM, not with a password.
  iam_database_authentication_enabled = true

  # Only reachable from inside the VPC, see security_group.tf.
  publicly_accessible    = false
  db_subnet_group_name   = var.subnet_group_name
  vpc_security_group_ids = [aws_security_group.database.id]
  multi_az               = var.multi_az

  backup_retention_period = var.backup_retention_days
  copy_tags_to_snapshot   = true

  enabled_cloudwatch_logs_exports = ["postgresql"]

  deletion_protection       = var.protect_from_deletion
  skip_final_snapshot       = !var.protect_from_deletion
  final_snapshot_identifier = var.protect_from_deletion ? "${local.instance_name}-final" : null

  tags = { Name = local.instance_name }

  # RDS would create the log group itself, without encryption or an end date.
  depends_on = [aws_cloudwatch_log_group.postgresql]
}

resource "aws_db_parameter_group" "application" {
  name        = "${local.instance_name}-postgres${var.postgres_major_version}"
  description = "PostgreSQL settings of ${local.instance_name}"
  family      = "postgres${var.postgres_major_version}"

  # Refuse any connection that is not encrypted.
  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }

  # Who connected and when. Statements are not logged: they could contain personal data.
  parameter {
    name  = "log_connections"
    value = "all"
  }

  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  # A new major version needs a new group; make it before the old one is removed.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudwatch_log_group" "postgresql" {
  name              = "/aws/rds/instance/${local.instance_name}/postgresql"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.database.arn
}
