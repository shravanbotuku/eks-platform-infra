# PostgreSQL for loan-review. The other application, loan-portal, stores nothing.
module "loan_review_database" {
  source = "../modules/postgres-database"

  name_prefix  = local.name_prefix
  application  = "loan-review"
  services     = ["api", "audit"]
  cluster_name = data.aws_eks_cluster.platform.name

  secrets_path           = "${var.project}/${var.environment}" # the path External Secrets may read
  admin_password_version = var.admin_password_version

  vpc_id                    = data.aws_vpc.platform.id
  subnet_group_name         = data.aws_db_subnet_group.database.name
  cluster_security_group_id = data.aws_eks_cluster.platform.vpc_config[0].cluster_security_group_id
  vpn_security_group_id     = one(data.aws_security_group.vpn[*].id)

  postgres_major_version = var.postgres_major_version
  instance_class         = var.instance_class
  storage_gb             = var.storage_gb
  multi_az               = var.multi_az
  backup_retention_days  = var.backup_retention_days
  log_retention_days     = var.log_retention_days
  protect_from_deletion  = var.protect_from_deletion
}
