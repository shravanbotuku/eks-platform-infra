module "argocd" {
  source = "../modules/argocd"

  chart_version      = var.argocd_chart_version
  apps_chart_version = var.argocd_apps_chart_version
  high_availability  = var.argocd_ha

  create_root_application = var.create_root_application
  root_repo_url           = var.gitops_repo_url
  root_revision           = var.gitops_revision
  root_path               = var.gitops_root_path

  # What this cluster tells the gitops repository about itself. The gitops chart
  # fills the Karpenter, load balancer and storage settings from these, so it
  # holds no cluster, network or account identifiers. The account ID is not
  # passed: charts that need it can read it from the cluster.
  root_values = {
    environment                = var.environment
    region                     = var.region
    clusterName                = data.aws_eks_cluster.this.name
    vpcId                      = data.aws_vpc.this.id
    karpenterNodeRole          = data.aws_iam_role.karpenter_node.name
    karpenterInterruptionQueue = data.aws_sqs_queue.karpenter_interruption.name
  }
}
