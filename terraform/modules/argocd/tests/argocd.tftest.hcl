# Plan-only tests with a mocked Helm provider: no cluster is needed.

mock_provider "helm" {}

variables {
  chart_version           = "10.20.12"
  apps_chart_version      = "2.0.10"
  high_availability       = false
  create_root_application = true
  root_repo_url           = "https://github.com/example/gitops.git"
  root_revision           = "main"
  root_path               = "root"
  root_values = {
    environment       = "dev"
    clusterName       = "platform-dev"
    gitopsRevision    = "main"
    loadBalancerCidrs = { external = ["10.0.0.0/24", "10.0.1.0/24"], internal = ["10.0.8.0/26", "10.0.8.64/26"] }
  }
}

run "single_replica_on_system_nodes" {
  command = plan

  assert {
    condition     = helm_release.argocd.version == "10.20.12"
    error_message = "The chart version must be the pinned one."
  }

  assert {
    condition     = yamldecode(helm_release.argocd.values[0]).global.nodeSelector["node-role"] == "system"
    error_message = "ArgoCD must be pinned to the system nodes."
  }

  assert {
    condition     = yamldecode(helm_release.argocd.values[0]).global.tolerations[0].key == "CriticalAddonsOnly"
    error_message = "ArgoCD must tolerate the system node taint."
  }

  assert {
    condition     = yamldecode(helm_release.argocd.values[0]).server.replicas == 1 && yamldecode(helm_release.argocd.values[0])["redis-ha"].enabled == false
    error_message = "Without high availability there is one replica and no Redis HA."
  }
}

run "high_availability" {
  command = plan

  variables {
    high_availability = true
  }

  assert {
    condition     = yamldecode(helm_release.argocd.values[0]).server.replicas == 2 && yamldecode(helm_release.argocd.values[0])["redis-ha"].enabled == true
    error_message = "High availability needs two server replicas and Redis HA."
  }

  assert {
    condition     = yamldecode(helm_release.argocd.values[0])["redis-ha"].tolerations[0].key == "CriticalAddonsOnly"
    error_message = "The Redis HA subchart needs its own toleration."
  }
}

run "root_application_points_at_gitops" {
  command = plan

  assert {
    condition     = length(helm_release.root_application) == 1
    error_message = "The root Application release must exist."
  }

  assert {
    condition     = yamldecode(helm_release.root_application[0].values[0]).applications.root.source.repoURL == "https://github.com/example/gitops.git"
    error_message = "The root Application must point at the gitops repository."
  }

  assert {
    condition     = yamldecode(helm_release.root_application[0].values[0]).applications.root.source.helm.valuesObject.clusterName == "platform-dev"
    error_message = "The cluster facts must reach the gitops repository as chart values."
  }

  assert {
    condition     = yamldecode(helm_release.root_application[0].values[0]).applications.root.syncPolicy.automated.selfHeal == true
    error_message = "The root Application must self-heal."
  }
}

run "root_application_gets_revision_and_load_balancer_ranges" {
  command = plan

  assert {
    condition     = yamldecode(helm_release.root_application[0].values[0]).applications.root.source.helm.valuesObject.gitopsRevision == "main"
    error_message = "The root chart must receive gitopsRevision."
  }

  assert {
    condition     = yamldecode(helm_release.root_application[0].values[0]).applications.root.source.helm.valuesObject.loadBalancerCidrs.internal == ["10.0.8.0/26", "10.0.8.64/26"]
    error_message = "The internal load balancer ranges must reach the root chart as a list."
  }
}

run "no_root_application_until_the_repository_exists" {
  command = plan

  variables {
    create_root_application = false
  }

  assert {
    condition     = length(helm_release.root_application) == 0
    error_message = "No root Application release when it is switched off."
  }
}
