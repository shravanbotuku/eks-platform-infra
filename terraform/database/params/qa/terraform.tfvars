# Database of qa. Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "qa"

postgres_major_version = "18"
instance_class         = "db.t4g.micro"
storage_gb             = 20
multi_az               = false

backup_retention_days = 7
log_retention_days    = 30
protect_from_deletion = false

admin_password_version = 1 # raise by one to change the administrator's password

vpn_security_group_name = null # no VPN in qa
