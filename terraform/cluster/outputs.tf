output "cluster_name" {
  description = "Cluster name."
  value       = module.eks_cluster.cluster_name
}

output "cluster_version" {
  description = "Kubernetes version of the control plane."
  value       = module.eks_cluster.cluster_version
}

output "cluster_endpoint" {
  description = "Private API endpoint. Reachable only from inside the VPC."
  value       = module.eks_cluster.cluster_endpoint
}

output "cluster_security_group_id" {
  description = "Security group of the control plane and the nodes."
  value       = module.eks_cluster.cluster_security_group_id
}

output "node_role_arn" {
  description = "IAM role of the system nodes."
  value       = module.eks_cluster.node_role_arn
}

output "kms_key_arn" {
  description = "Cluster KMS key."
  value       = module.eks_cluster.kms_key_arn
}

output "karpenter_node_role_name" {
  description = "Role for Karpenter-created nodes (the EC2NodeClass `role`)."
  value       = module.karpenter.node_role_name
}

output "karpenter_interruption_queue_name" {
  description = "Interruption queue (the chart's `settings.interruptionQueue`)."
  value       = module.karpenter.interruption_queue_name
}

output "karpenter_controller_role_arn" {
  description = "Role of the Karpenter controller pod."
  value       = module.karpenter.controller_role_arn
}

output "addon_role_arns" {
  description = "Role of each add-on. external-dns is missing when the environment has no DNS zone."
  value       = module.addon_roles.role_arns
}
