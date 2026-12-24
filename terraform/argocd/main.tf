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
  # holds no cluster, network or account identifiers. Three values below contain
  # the account ID: they exist only in the cluster and the state, never in Git.
  root_values = merge({
    environment                = var.environment
    region                     = var.region
    clusterName                = data.aws_eks_cluster.platform.name
    vpcId                      = data.aws_vpc.platform.id
    karpenterNodeRole          = data.aws_iam_role.karpenter_node.name
    karpenterInterruptionQueue = data.aws_sqs_queue.karpenter_interruption.name

    # Where the application images are. The deploy repositories hold only the name.
    imageRegistry = local.image_registry

    # The web firewall of the external load balancer (empty: none) and the bucket
    # both load balancers write their access logs to.
    webAclArn        = join("", data.aws_wafv2_web_acl.external[*].arn)
    accessLogsBucket = data.aws_s3_bucket.alb_logs.bucket

    # The security group of the internal load balancer (empty: the controller makes an open one).
    internalBalancerSecurityGroup = join("", aws_security_group.internal_balancer[*].id)

    # The security group of Grafana's own load balancer (empty: Grafana uses the internal one).
    dashboardsBalancerSecurityGroup = join("", aws_security_group.dashboards_balancer[*].id)

    # Whether to fetch the GitHub login secret for ArgoCD.
    argocdGithubLogin = local.dns_zone_name != null && var.argocd_admin_github_user_id != null

    # Where each application's database is, without any password. Empty until one exists.
    databases = local.databases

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
