# Database of prod. Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "prod"

postgres_major_version = "18"
instance_class         = "db.t4g.small"
storage_gb             = 20
multi_az               = true # a standby in a second zone

backup_retention_days = 30
log_retention_days    = 90
protect_from_deletion = true

admin_password_version = 1 # raise by one to change the administrator's password

vpn_security_group_name = null # no VPN in prod
