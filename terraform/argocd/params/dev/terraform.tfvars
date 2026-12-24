# ArgoCD for dev. Applied in this project, from an operator machine over the Client VPN.
# Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "dev"

# Latest stable releases when this was written (ArgoCD v3.6.6). Upgrading is a change to these two lines.
argocd_chart_version      = "10.20.12"
argocd_apps_chart_version = "2.0.10"
argocd_ha                 = false

# The root Application installs everything in eks-platform-gitops. false installs ArgoCD alone.
create_root_application = true
gitops_repo_url         = "https://github.com/shravanbotuku/eks-platform-gitops.git"
gitops_revision         = "main"
gitops_root_path        = "root"

# Signs in to ArgoCD with GitHub and is admin. null: local admin account only.
argocd_admin_github_user_id = "358654615" # shravanbotuku; find yours at https://api.github.com/users/<name>

# Same value as in terraform/network/params/dev: that root creates the firewall, this one hands it to gitops.
enable_waf = true

# Only people on this Client VPN reach the internal load balancer (ArgoCD and internal applications).
# A name here opens everything behind it, and loan-review has no login yet, so developers are not here.
vpn_security_group_names = ["client-vpn-dev-platform-vpn"]

# These reach Grafana, on its own load balancer (about $0.02 an hour more). Developers get nothing else.
dashboards_vpn_security_group_names = ["client-vpn-dev-platform-vpn", "client-vpn-dev-developers-vpn"]
