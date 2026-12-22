# The database's own administrator, and the only password. It is used once, to create the
# other users in PostgreSQL, and is then kept for emergencies. Everyone else signs in with IAM.

# Ephemeral: the password exists only while Terraform runs. Every run makes a new one, but
# it is written only when admin_password_version changes (or the resource is new).
ephemeral "random_password" "admin" {
  length  = 40
  special = false # no characters that need escaping in a connection string
}

resource "aws_secretsmanager_secret" "admin" {
  name        = "${var.secrets_path}/${var.application}/database/admin"
  description = "Administrator login of ${local.instance_name}"

  # Deleted at once, so the same name can be created again at the next rebuild. Nothing is
  # lost: a new database gets a new password.
  recovery_window_in_days = 0
}

# Needs the database's address, so it is written after the database exists. If a run stops
# between the two, raise admin_password_version: it sets both sides again.
resource "aws_secretsmanager_secret_version" "admin" {
  secret_id = aws_secretsmanager_secret.admin.id

  secret_string_wo = jsonencode({
    host     = aws_db_instance.application.address
    port     = aws_db_instance.application.port
    database = local.database_name
    username = aws_db_instance.application.username
    password = ephemeral.random_password.admin.result
  })
  secret_string_wo_version = var.admin_password_version
}
