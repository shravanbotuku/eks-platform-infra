# ArgoCD for dev. Applied in this project, from an operator machine over the Client VPN.
# Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "dev"

# Latest stable releases when this was written (ArgoCD v3.6.6). Upgrading is a change to these two lines.
argocd_chart_version      = "10.20.12"
argocd_apps_chart_version = "2.0.10"
argocd_ha                 = false

# Switch to true once eks-platform-gitops has its root chart. Until then there is nothing to sync.
create_root_application = false
gitops_repo_url         = "https://github.com/shravanbotuku/eks-platform-gitops.git"
gitops_revision         = "main"
gitops_root_path        = "root"

# Signs in to ArgoCD with GitHub and is admin. null: local admin account only.
argocd_admin_github_user_id = "358654615" # shravanbotuku; find yours at https://api.github.com/users/<name>

# Same value as in terraform/network/params/dev: that root creates the firewall, this one hands it to gitops.
enable_waf = true
