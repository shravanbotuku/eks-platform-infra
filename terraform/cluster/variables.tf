# No defaults: every value comes from params/<env>/terraform.tfvars.

variable "region" {
  description = "AWS region."
  type        = string
}

variable "project" {
  description = "Project name, the first part of every resource name."
  type        = string
}

variable "environment" {
  description = "Environment: dev, qa or prod."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "environment must be dev, qa or prod."
  }
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version."
  type        = string
}

variable "admin_permission_set" {
  description = "IAM Identity Center permission set whose role gets cluster admin."
  type        = string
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
  description = "EKS AMI type for the system node group."
  type        = string
}

variable "node_release_version" {
  description = "Pinned EKS AMI release for the system node group."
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
