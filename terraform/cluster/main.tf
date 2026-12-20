module "eks" {
  source = "../modules/eks-cluster"

  name               = local.name
  kubernetes_version = var.kubernetes_version
  subnet_ids         = data.aws_subnets.private.ids

  admin_role_arns    = local.admin_role_arns
  log_types          = var.log_types
  log_retention_days = var.log_retention_days
  addon_versions     = var.addon_versions

  node_instance_types  = var.node_instance_types
  node_ami_type        = var.node_ami_type
  node_release_version = var.node_release_version
  node_desired_size    = var.node_desired_size
  node_min_size        = var.node_min_size
  node_max_size        = var.node_max_size
  node_disk_size       = var.node_disk_size
}
