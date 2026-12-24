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

variable "argocd_chart_version" {
  description = "Version of the argo-cd Helm chart."
  type        = string
}

variable "argocd_apps_chart_version" {
  description = "Version of the argocd-apps Helm chart (creates the root Application)."
  type        = string
}

variable "argocd_ha" {
  description = "true: high-availability ArgoCD (two replicas, Redis HA). false: one replica of each."
  type        = bool
}

variable "create_root_application" {
  description = "Create the root Application. Keep false until the gitops repository has its root chart."
  type        = bool
}

variable "gitops_repo_url" {
  description = "Public Git URL of the gitops repository."
  type        = string
}

variable "gitops_revision" {
  description = "Branch, tag or commit of the gitops repository that this environment follows."
  type        = string
}

variable "gitops_root_path" {
  description = "Folder of the gitops repository that holds the root chart."
  type        = string
}

variable "argocd_admin_github_user_id" {
  description = "Numeric GitHub user ID that signs in to ArgoCD as admin. null: no GitHub login."
  type        = string
}

variable "enable_waf" {
  description = "Attach the web firewall to the external load balancer. Same value as in the network root, which creates it."
  type        = bool
}

variable "vpn_security_group_names" {
  description = "Security groups of the Client VPNs, the only sources the internal load balancer accepts. Empty: any address that can reach it."
  type        = list(string)
}

variable "dashboards_vpn_security_group_names" {
  description = "Security groups of the Client VPNs that may reach Grafana, on a load balancer of its own. Empty: Grafana shares the internal load balancer."
  type        = list(string)
}
