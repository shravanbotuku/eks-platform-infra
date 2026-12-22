variable "cluster_name" {
  description = "Cluster name. Also the discovery tag value and the prefix of every resource name."
  type        = string
}

variable "cluster_security_group_id" {
  description = "Security group EKS created for the cluster. Karpenter nodes use it, so it gets the discovery tag."
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace the Karpenter chart is installed in."
  type        = string
  default     = "kube-system"
}

variable "service_account" {
  description = "Kubernetes service account of the Karpenter controller."
  type        = string
  default     = "karpenter"
}
