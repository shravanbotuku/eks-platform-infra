# eks-platform-infra

> Work in progress. The design is final; the build has not started. Nothing below is a measured result yet.

Terraform for the cloud and cluster layers of an EKS platform that hosts internal and external applications
from many teams. This repo is the entry point of a three-repo project:

| Repo | Layer |
|---|---|
| `eks-platform-infra` (this repo) | Cloud and cluster: network, EKS, nodes, identity, ArgoCD bootstrap, per-app AWS resources |
| `eks-platform-gitops` | Platform services, policies, tenancy, ArgoCD ApplicationSets |
| `eks-platform-apps` | Demo applications, image pipeline, per-environment settings |

An independent reference architecture, built from scratch. See [docs/architecture.md](docs/architecture.md)
for the design and [docs/PLAN.md](docs/PLAN.md) for the build order.

## License

MIT
