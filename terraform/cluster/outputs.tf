output "cluster_name" {
  description = "Cluster name."
  value       = module.eks.cluster_name
}

output "cluster_version" {
  description = "Kubernetes version of the control plane."
  value       = module.eks.cluster_version
}

output "cluster_endpoint" {
  description = "Private API endpoint. Reachable only from inside the VPC."
  value       = module.eks.cluster_endpoint
}

output "cluster_security_group_id" {
  description = "Security group of the control plane and the nodes."
  value       = module.eks.cluster_security_group_id
}

output "node_role_arn" {
  description = "IAM role of the system nodes."
  value       = module.eks.node_role_arn
}

output "kms_key_arn" {
  description = "Cluster KMS key."
  value       = module.eks.kms_key_arn
}
