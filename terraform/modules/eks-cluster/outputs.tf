output "cluster_name" {
  description = "Cluster name."
  value       = aws_eks_cluster.platform.name
}

output "cluster_arn" {
  description = "Cluster ARN."
  value       = aws_eks_cluster.platform.arn
}

output "cluster_version" {
  description = "Kubernetes version of the control plane."
  value       = aws_eks_cluster.platform.version
}

output "cluster_endpoint" {
  description = "Private API endpoint. Reachable only from inside the VPC."
  value       = aws_eks_cluster.platform.endpoint
}

output "cluster_certificate_authority" {
  description = "Base64 CA certificate of the API server."
  value       = aws_eks_cluster.platform.certificate_authority[0].data
}

output "cluster_security_group_id" {
  description = "Security group EKS created for the control plane and the nodes."
  value       = aws_eks_cluster.platform.vpc_config[0].cluster_security_group_id
}

output "node_role_arn" {
  description = "IAM role of the system nodes."
  value       = aws_iam_role.node.arn
}

output "kms_key_arn" {
  description = "Cluster KMS key."
  value       = aws_kms_key.cluster.arn
}
