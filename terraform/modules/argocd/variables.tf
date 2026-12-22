variable "namespace" {
  description = "Namespace ArgoCD is installed in."
  type        = string
  default     = "argocd"
}

variable "chart_version" {
  description = "Version of the argo-cd Helm chart. Pinned: an upgrade is a reviewed change."
  type        = string
}

variable "apps_chart_version" {
  description = "Version of the argocd-apps Helm chart, used to create the root Application."
  type        = string
}

variable "high_availability" {
  description = "false: one replica of each component. true: two replicas where it matters, and Redis HA."
  type        = bool
}

variable "node_selector" {
  description = "Labels of the nodes ArgoCD runs on. The system node group carries node-role=system."
  type        = map(string)
  default     = { "node-role" = "system" }
}

variable "create_root_application" {
  description = "Create the root Application. Keep false until the repository it points at exists."
  type        = bool
}

variable "root_repo_url" {
  description = "Git repository of the root Application (the gitops repository)."
  type        = string
}

variable "root_revision" {
  description = "Branch, tag or commit of the gitops repository."
  type        = string
}

variable "root_path" {
  description = "Folder of the gitops repository that holds the root Application's chart."
  type        = string
}

variable "root_values" {
  description = "Values given to the root chart: what the cluster provides to the gitops repository. Strings, plus nested objects such as the load balancer ranges."
  type        = any
}

variable "domain" {
  description = "DNS zone of the environment. ArgoCD is reached at argocd.<domain>. null: no web address."
  type        = string
  default     = null
}

variable "admin_github_user_id" {
  description = "Numeric GitHub user ID that signs in as ArgoCD admin. null: no GitHub login."
  type        = string
  default     = null

  validation {
    condition     = var.admin_github_user_id == null || can(regex("^[0-9]+$", var.admin_github_user_id))
    error_message = "admin_github_user_id is the number from https://api.github.com/users/<name>, not the user name."
  }
}
