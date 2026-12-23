# eks-platform-infra

> Work in progress. Nothing below is a measured result yet.

Terraform for the cloud and cluster layers of an EKS platform that hosts internal and external applications
from many teams. This repo is the entry point of the project:

| Repo | Layer |
|---|---|
| `eks-platform-infra` (this repo) | Cloud and cluster: network, EKS, nodes, identity, ArgoCD bootstrap, per-app AWS resources |
| `eks-platform-gitops` | Platform services, policies, tenancy, ArgoCD ApplicationSets |
| Six service repos and two deploy repos | Two synthetic applications, loan-portal and loan-review: code, image pipeline, per-environment settings |

An independent reference architecture, built from scratch. See [docs/architecture.md](docs/architecture.md)
for the design, [docs/PLAN.md](docs/PLAN.md) for the build order and
[docs/runbooks/rebuild.md](docs/runbooks/rebuild.md) to bring an environment up and take it down.

## Before you start

- **A private connection into the VPC.** The cluster API has no public endpoint, so `kubectl` and the ArgoCD install
  work only from inside the VPC or over a connection to it, such as a Client VPN. This repo does not create one.
- **A domain is optional.** Without one the platform runs without load balancers or public addresses; see
  [terraform/dns/README.md](terraform/dns/README.md).

## License

MIT
