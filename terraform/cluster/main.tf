module "eks_cluster" {
  source = "../modules/eks-cluster"

  cluster_name       = local.name_prefix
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

# The AWS side of Karpenter. The controller and its NodePool are installed later
# by ArgoCD; they use the role, the queue and the discovery tag created here.
module "karpenter" {
  source = "../modules/karpenter"

  cluster_name              = local.name_prefix
  cluster_security_group_id = module.eks_cluster.cluster_security_group_id

  # The node group must exist first: the controller needs somewhere to run, and
  # the access entry needs a working cluster.
  depends_on = [module.eks_cluster]
}
