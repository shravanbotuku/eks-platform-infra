# ArgoCD, installed with Helm, and the root Application that points it at the
# gitops repository. Nothing else lives here: ArgoCD manages every other object
# in the cluster, but it never manages its own install.

locals {
  # The system nodes are tainted so that only platform controllers run there.
  tolerations = [{
    key      = "CriticalAddonsOnly"
    operator = "Equal"
    value    = "true"
    effect   = "NoSchedule"
  }]

  # Starting sizes for the two small system nodes. They are requests, not
  # measurements: tune them from what the nodes show once everything runs.
  small = { requests = { cpu = "50m", memory = "128Mi" } }

  replicas = var.high_availability ? 2 : 1

  # Sign-in with GitHub needs a web address for GitHub to send people back to, and
  # someone to make admin. Without both, only the local admin account exists.
  github_login = var.domain != null && var.admin_github_user_id != null

  # An Application is healthy when what it installs is healthy. Without this ArgoCD
  # only waits for the Application object, so the next wave starts too early.
  # From the ArgoCD health documentation, "Argo CD App".
  application_health = <<-LUA
    hs = {}
    hs.status = "Progressing"
    hs.message = ""
    if obj.status ~= nil then
      if obj.status.health ~= nil then
        hs.status = obj.status.health.status
        if obj.status.health.message ~= nil then
          hs.message = obj.status.health.message
        end
      end
    end
    return hs
  LUA

  # The secret is not here: ArgoCD reads it from the Kubernetes Secret
  # argocd-dex-github, which the gitops repository fills from Secrets Manager.
  dex_config = yamlencode({
    connectors = [{
      type = "github"
      id   = "github"
      name = "GitHub"
      config = {
        clientID     = "$argocd-dex-github:clientID"
        clientSecret = "$argocd-dex-github:clientSecret"
      }
    }]
  })

  login_settings = {
    cm = {
      url          = "https://argocd.${coalesce(var.domain, "none")}"
      "dex.config" = local.dex_config
    }
    rbac = {
      # Anyone with a GitHub account gets past the login page, so the default is
      # no permissions. ArgoCD knows a GitHub user by the numeric user ID.
      "policy.default" = ""
      "policy.csv"     = "g, ${coalesce(var.admin_github_user_id, "none")}, role:admin"

      # Not the default "[groups]": GitHub organization names arrive as groups, so
      # anyone could create an organization named like the ID and become admin.
      scopes = "[email]"
    }
  }

  argocd_values = {
    global = {
      nodeSelector = merge({ "kubernetes.io/os" = "linux" }, var.node_selector)
      tolerations  = local.tolerations
    }

    configs = {
      cm = merge(
        { "resource.customizations.health.argoproj.io_Application" = local.application_health },
        { for key, value in local.login_settings.cm : key => value if local.github_login },
      )
      rbac = { for key, value in local.login_settings.rbac : key => value if local.github_login }
    }

    dex           = { enabled = local.github_login, resources = local.small }
    notifications = { enabled = false } # one pod fewer on the small system nodes

    server         = { replicas = local.replicas, resources = local.small }
    repoServer     = { replicas = local.replicas, resources = local.small }
    applicationSet = { replicas = local.replicas, resources = local.small }
    controller     = { replicas = local.replicas, resources = { requests = { cpu = "100m", memory = "256Mi" } } }
    redis          = { resources = local.small }

    # Redis HA is a subchart: it does not read the global placement above.
    "redis-ha" = {
      enabled      = var.high_availability
      nodeSelector = merge({ "kubernetes.io/os" = "linux" }, var.node_selector)
      tolerations  = local.tolerations
    }
  }

  # What the cluster provides to the gitops repository. Passed as chart values,
  # so the gitops repository holds no account, cluster or network identifiers.
  root_application = {
    root = {
      namespace = var.namespace
      project   = "default"

      source = {
        repoURL        = var.root_repo_url
        targetRevision = var.root_revision
        path           = var.root_path
        helm           = { valuesObject = var.root_values }
      }

      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = var.namespace
      }

      # No deletion finalizer on purpose: if the root Application were deleted after
      # ArgoCD itself, it would hang. Teardown deletes it first, see the README.
      syncPolicy = {
        automated   = { prune = true, selfHeal = true }
        syncOptions = ["ServerSideApply=true"] # some CRDs are too large for client-side apply
      }
    }
  }
}

resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = var.namespace
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version

  atomic  = true # roll back a failed install instead of leaving it half done
  timeout = 600

  values = [yamlencode(local.argocd_values)]
}

# A separate release, because an Application can only be created once ArgoCD's
# own definitions (CRDs) exist in the cluster.
resource "helm_release" "root_application" {
  count = var.create_root_application ? 1 : 0

  name       = "argocd-root"
  namespace  = var.namespace
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = var.apps_chart_version

  atomic  = true
  timeout = 300

  values = [yamlencode({ applications = local.root_application })]

  depends_on = [helm_release.argocd]
}
