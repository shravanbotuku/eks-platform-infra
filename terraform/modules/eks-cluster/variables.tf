variable "cluster_name" {
  description = "Cluster name. Also used as the prefix of every resource name."
  type        = string
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version, for example 1.36."
  type        = string

  validation {
    condition     = can(regex("^1\\.[0-9]+$", var.kubernetes_version))
    error_message = "kubernetes_version must look like 1.36."
  }
}

variable "subnet_ids" {
  description = "Private subnets for the control-plane network interfaces and the nodes."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "EKS needs subnets in at least two availability zones."
  }
}

variable "admin_role_arns" {
  description = "IAM roles that get cluster admin through an access entry. Give the full role ARN, including its path."
  type        = list(string)
}

variable "log_types" {
  description = "Control-plane log types sent to CloudWatch."
  type        = list(string)
}

variable "log_retention_days" {
  description = "Days to keep control-plane logs."
  type        = number
}

variable "addon_versions" {
  description = "Pinned version of each EKS add-on."
  type = object({
    vpc_cni                = string
    kube_proxy             = string
    eks_pod_identity_agent = string
    coredns                = string
    aws_ebs_csi_driver     = string
    metrics_server         = string
  })
}

variable "node_instance_types" {
  description = "Instance types for the system node group."
  type        = list(string)
}

variable "node_ami_type" {
  description = "EKS AMI type for the system node group, for example AL2023_ARM_64_STANDARD."
  type        = string
}

variable "node_release_version" {
  description = "Pinned EKS AMI release for the system node group, for example 1.36.7-20261216."
  type        = string
}

variable "node_desired_size" {
  description = "Number of system nodes to start with."
  type        = number
}

variable "node_min_size" {
  description = "Fewest system nodes."
  type        = number
}

variable "node_max_size" {
  description = "Most system nodes."
  type        = number
}

variable "node_disk_size" {
  description = "Root volume size of each system node, in GiB."
  type        = number
}
