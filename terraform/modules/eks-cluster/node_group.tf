# System node group: a small, fixed base for platform controllers (ArgoCD,
# Karpenter, CoreDNS, policy and DNS controllers). Karpenter cannot run on the
# nodes it creates, so it needs this group. Tenant apps never land here.

resource "aws_launch_template" "system" {
  name_prefix = "${var.cluster_name}-system-"
  description = "System nodes of ${var.cluster_name}"

  # No image and no user data: EKS picks the AMI from ami_type and
  # release_version and writes the node bootstrap itself.

  # IMDSv2 only, and a hop limit of 1: a pod cannot reach the instance metadata
  # service, so it cannot take the node role's credentials.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = var.node_disk_size
      volume_type           = "gp3"
      encrypted             = true # account default EBS key
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${var.cluster_name}-system" }
  }

  tag_specifications {
    resource_type = "volume"
    tags          = { Name = "${var.cluster_name}-system" }
  }
}

resource "aws_eks_node_group" "system" {
  cluster_name    = aws_eks_cluster.platform.name
  node_group_name = "system"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.subnet_ids

  version         = aws_eks_cluster.platform.version
  ami_type        = var.node_ami_type
  release_version = var.node_release_version
  capacity_type   = "ON_DEMAND"
  instance_types  = var.node_instance_types

  scaling_config {
    desired_size = var.node_desired_size
    min_size     = var.node_min_size
    max_size     = var.node_max_size
  }

  # Replace one node at a time during upgrades.
  update_config {
    max_unavailable = 1
  }

  launch_template {
    id      = aws_launch_template.system.id
    version = aws_launch_template.system.latest_version
  }

  labels = {
    "node-role" = "system"
  }

  # Only pods that tolerate this taint run here: EKS add-ons and platform
  # controllers. Everything else waits for Karpenter nodes.
  taint {
    key    = "CriticalAddonsOnly"
    value  = "true"
    effect = "NO_SCHEDULE"
  }

  depends_on = [
    aws_iam_role_policy_attachment.node,
    aws_eks_addon.vpc_cni,
    aws_eks_addon.kube_proxy,
    aws_eks_addon.pod_identity_agent,
  ]
}
