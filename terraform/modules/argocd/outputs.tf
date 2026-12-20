output "namespace" {
  description = "Namespace ArgoCD runs in."
  value       = helm_release.argocd.namespace
}

output "chart_version" {
  description = "Installed argo-cd chart version."
  value       = helm_release.argocd.version
}

output "root_application_created" {
  description = "Whether the root Application exists."
  value       = var.create_root_application
}
