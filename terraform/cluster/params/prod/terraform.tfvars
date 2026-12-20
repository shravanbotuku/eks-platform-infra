# Cluster for prod. Template, not applied in this project.
# Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "prod"

# 1.36, one below the newest: upgrading to 1.37 is its own follow-up project.
kubernetes_version = "1.36"

# Gets cluster admin through an access entry. The role is looked up by name.
admin_permission_set = "AccountAdmin"

log_types          = ["api", "audit", "authenticator"]
log_retention_days = 90

# Versions checked with `aws eks describe-addon-versions --kubernetes-version 1.36`.
addon_versions = {
  vpc_cni                = "v1.23.4-eksbuild.3"
  kube_proxy             = "v1.36.0-eksbuild.75"
  eks_pod_identity_agent = "v1.5.0-eksbuild.3"
  coredns                = "v1.14.7-eksbuild.48"
  aws_ebs_csi_driver     = "v1.69.1-eksbuild.1"
  metrics_server         = "v0.9.1-eksbuild.4"
}

# Three Graviton nodes, one per zone, so a zone failure keeps the controllers up.
# Apps run on Karpenter nodes.
node_instance_types = ["t4g.medium"]
node_ami_type       = "AL2023_ARM_64_STANDARD"
# From the SSM parameter
# /aws/service/eks/optimized-ami/1.36/amazon-linux-2023/arm64/standard/recommended/release_version
node_release_version = "1.36.7-20261216"
node_desired_size    = 3
node_min_size        = 3
node_max_size        = 4
node_disk_size       = 20
