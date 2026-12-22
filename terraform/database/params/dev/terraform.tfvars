# Database of dev. Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "dev"

postgres_major_version = "18"
instance_class         = "db.t4g.micro"
storage_gb             = 20
multi_az               = false

backup_retention_days = 1
log_retention_days    = 7
protect_from_deletion = false # demo data, destroyed after every session

admin_password_version = 1 # raise by one to change the administrator's password

# Database administrators connect over the Client VPN and sign in with IAM.
vpn_security_group_name = "client-vpn-dev-platform-vpn"
