# EKS add-ons, each at a pinned version. Two groups:
# - Before the nodes: networking and the Pod Identity agent. A node only
#   becomes Ready once the VPC CNI runs on it.
# - After the nodes: add-ons with Deployments, which need a node to run on.
#   CoreDNS, the EBS CSI controller and metrics-server tolerate the
#   CriticalAddonsOnly taint of the system nodes by default.

# --- Before the nodes ---------------------------------------------------------

resource "aws_eks_addon" "vpc_cni" {
  cluster_name  = aws_eks_cluster.platform.name
  addon_name    = "vpc-cni"
  addon_version = var.addon_versions.vpc_cni

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  configuration_values = jsonencode({
    env = {
      # Hand out /28 prefixes instead of single IPs: many more pods per node.
      ENABLE_PREFIX_DELEGATION = "true"
      WARM_PREFIX_TARGET       = "1"
    }
    # Enforce Kubernetes NetworkPolicy, used for tenant isolation.
    enableNetworkPolicy = "true"
  })

  pod_identity_association {
    service_account = "aws-node"
    role_arn        = aws_iam_role.vpc_cni.arn
  }
}

resource "aws_eks_addon" "kube_proxy" {
  cluster_name  = aws_eks_cluster.platform.name
  addon_name    = "kube-proxy"
  addon_version = var.addon_versions.kube_proxy

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}

resource "aws_eks_addon" "pod_identity_agent" {
  cluster_name  = aws_eks_cluster.platform.name
  addon_name    = "eks-pod-identity-agent"
  addon_version = var.addon_versions.eks_pod_identity_agent

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}

# --- After the nodes ----------------------------------------------------------

resource "aws_eks_addon" "coredns" {
  cluster_name  = aws_eks_cluster.platform.name
  addon_name    = "coredns"
  addon_version = var.addon_versions.coredns

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  depends_on = [aws_eks_node_group.system]
}

resource "aws_eks_addon" "ebs_csi" {
  cluster_name  = aws_eks_cluster.platform.name
  addon_name    = "aws-ebs-csi-driver"
  addon_version = var.addon_versions.aws_ebs_csi_driver

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  pod_identity_association {
    service_account = "ebs-csi-controller-sa"
    role_arn        = aws_iam_role.ebs_csi.arn
  }

  depends_on = [aws_eks_node_group.system]
}

resource "aws_eks_addon" "metrics_server" {
  cluster_name  = aws_eks_cluster.platform.name
  addon_name    = "metrics-server"
  addon_version = var.addon_versions.metrics_server

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  depends_on = [aws_eks_node_group.system]
}
