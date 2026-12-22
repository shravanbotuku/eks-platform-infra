module "argocd" {
  source = "../modules/argocd"

  chart_version      = var.argocd_chart_version
  apps_chart_version = var.argocd_apps_chart_version
  high_availability  = var.argocd_ha

  create_root_application = var.create_root_application
  root_repo_url           = var.gitops_repo_url
  root_revision           = var.gitops_revision
  root_path               = var.gitops_root_path

  # GitHub login is used only if the environment also has a DNS zone.
  domain               = local.dns_zone_name
  admin_github_user_id = var.argocd_admin_github_user_id

  # What this cluster tells the gitops repository about itself. The gitops chart
  # fills the Karpenter, load balancer and storage settings from these, so it
  # holds no cluster, network or account identifiers. The account ID is not
  # passed: charts that need it can read it from the cluster.
  root_values = merge({
    environment                = var.environment
    region                     = var.region
    clusterName                = data.aws_eks_cluster.platform.name
    vpcId                      = data.aws_vpc.platform.id
    karpenterNodeRole          = data.aws_iam_role.karpenter_node.name
    karpenterInterruptionQueue = data.aws_sqs_queue.karpenter_interruption.name

    # The branch or tag every child Application follows, the same as the root's own.
    gitopsRevision = var.gitops_revision

    # Source ranges of the two load balancers, sorted so the plan stays stable.
    loadBalancerCidrs = {
      external = sort([for id in data.aws_subnets.public.ids : data.aws_subnet.load_balancer[id].cidr_block])
      internal = sort([for id in data.aws_subnets.internal_lb.ids : data.aws_subnet.load_balancer[id].cidr_block])
    }
    },
    # The DNS zone, only when there is one: compact() drops a null.
    { for zone in compact([local.dns_zone_name]) : "domains" => { (var.environment) = zone } },
  )
}
