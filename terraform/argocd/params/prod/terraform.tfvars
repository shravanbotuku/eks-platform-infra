# ArgoCD for prod. Template, not applied in this project.
# Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "prod"

# Latest stable releases when this was written (ArgoCD v3.6.6). Upgrading is a change to these two lines.
argocd_chart_version      = "10.20.12"
argocd_apps_chart_version = "2.0.10"
argocd_ha                 = true

create_root_application = false
gitops_repo_url         = "https://github.com/shravanbotuku/eks-platform-gitops.git"
gitops_revision         = "main"
gitops_root_path        = "root"

# Signs in to ArgoCD with GitHub and is admin. null: local admin account only.
argocd_admin_github_user_id = null

# Same value as in terraform/network/params/prod: that root creates the firewall, this one hands it to gitops.
enable_waf = true

vpn_security_group_names            = [] # no VPN in prod
dashboards_vpn_security_group_names = []
