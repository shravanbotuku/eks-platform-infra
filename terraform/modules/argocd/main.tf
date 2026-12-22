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

  argocd_values = {
    global = {
      nodeSelector = merge({ "kubernetes.io/os" = "linux" }, var.node_selector)
      tolerations  = local.tolerations
    }

    # Local admin only, and no SSO or notifications in the lab: two fewer pods on the system nodes.
    dex           = { enabled = false }
    notifications = { enabled = false }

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
