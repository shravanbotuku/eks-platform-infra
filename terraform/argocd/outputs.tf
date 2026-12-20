output "argocd_namespace" {
  description = "Namespace ArgoCD runs in."
  value       = module.argocd.namespace
}

output "argocd_chart_version" {
  description = "Installed argo-cd chart version."
  value       = module.argocd.chart_version
}

output "root_application_created" {
  description = "Whether the root Application exists."
  value       = module.argocd.root_application_created
}
