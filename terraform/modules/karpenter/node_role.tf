# The role that nodes created by Karpenter run as. Karpenter makes the EC2
# instance profile itself from this role, so the EC2NodeClass only names the role.

data "aws_iam_policy_document" "node_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "node" {
  name               = "${var.cluster_name}-karpenter-node"
  assume_role_policy = data.aws_iam_policy_document.node_trust.json
}

# Same three policies as the system node group: no CNI policy here either. The
# VPC CNI gets its AWS permissions through Pod Identity (see the eks-cluster
# module), which applies to every node, so a pod cannot use the node's credentials.
resource "aws_iam_role_policy_attachment" "node" {
  for_each = toset([
    "AmazonEKSWorkerNodePolicy",          # join the cluster
    "AmazonEC2ContainerRegistryPullOnly", # pull images from ECR
    "AmazonSSMManagedInstanceCore",       # Session Manager instead of SSH
  ])

  role       = aws_iam_role.node.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/${each.value}"
}

# Lets a node using this role join the cluster. EC2_LINUX needs no policy
# association: it only grants the node identity, not any Kubernetes permissions.
resource "aws_eks_access_entry" "node" {
  cluster_name  = var.cluster_name
  principal_arn = aws_iam_role.node.arn
  type          = "EC2_LINUX"
}

# Karpenter finds the security group for its nodes by this tag.
resource "aws_ec2_tag" "discovery" {
  resource_id = var.cluster_security_group_id
  key         = "karpenter.sh/discovery"
  value       = var.cluster_name
}
