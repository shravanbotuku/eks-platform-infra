# Created before the cluster so it gets the KMS key and retention. Otherwise
# EKS creates it itself, unencrypted and kept forever.
resource "aws_cloudwatch_log_group" "cluster" {
  name              = local.log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.cluster.arn
}

resource "aws_eks_cluster" "platform" {
  name     = var.cluster_name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.cluster.arn

  # EKS would otherwise install unmanaged copies of the VPC CNI, CoreDNS and
  # kube-proxy. addons.tf installs them as managed, pinned add-ons instead.
  bootstrap_self_managed_addons = false

  # Access entries only (no aws-auth ConfigMap). Whoever creates the cluster,
  # here the CI apply role, gets no Kubernetes access by default.
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }

  # Private cluster: the API is reachable only from inside the VPC. People reach
  # it over Client VPN (a separate project); Terraform only calls AWS APIs.
  vpc_config {
    subnet_ids              = var.subnet_ids
    endpoint_private_access = true
    endpoint_public_access  = false
  }

  encryption_config {
    resources = ["secrets"]

    provider {
      key_arn = aws_kms_key.cluster.arn
    }
  }

  enabled_cluster_log_types = var.log_types

  # Stay on standard support. If the version ages out, EKS upgrades it instead
  # of moving it to extended support, which costs six times as much per hour.
  upgrade_policy {
    support_type = "STANDARD"
  }

  depends_on = [
    aws_cloudwatch_log_group.cluster,
    aws_iam_role_policy_attachment.cluster,
    aws_iam_role_policy.cluster_kms,
  ]
}

# --- Access entries ----------------------------------------------------------

resource "aws_eks_access_entry" "admin" {
  for_each = toset(var.admin_role_arns)

  cluster_name  = aws_eks_cluster.platform.name
  principal_arn = each.value
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "admin" {
  for_each = toset(var.admin_role_arns)

  cluster_name  = aws_eks_cluster.platform.name
  principal_arn = aws_eks_access_entry.admin[each.value].principal_arn
  policy_arn    = "arn:${local.partition}:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}
