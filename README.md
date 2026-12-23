# eks-platform-infra

A private Kubernetes platform on AWS, designed for companies that cannot afford an open door.

This is a personal project. I built it from scratch and ran it on real AWS services, with a sample loan application on top.
Terraform builds the AWS side and the cluster. ArgoCD then installs the platform services and the applications from git.

**The risk.** By default, EKS puts the control panel of a cluster on the internet, protected by a login. One stolen login can
then be enough to reach customer data.

**What I built.** A cluster with no public control panel. People come in through a VPN and a sign-in. Pipelines hold no
stored keys. Every new application starts closed off from the others.

**What it takes.** About 26 minutes of build time for the network, the cluster and the platform services (the VPN is extra),
and about $0.50 an hour while it runs. That is a development setup. [What production still needs](#what-is-missing) is listed at the end.

<picture>
  <source media="(max-width: 600px)" srcset="docs/images/architecture-phone.png">
  <img alt="A private EKS cluster on AWS. Customers reach only a public load balancer, engineers come through a VPN, and the internet has no path to the Kubernetes API" src="docs/images/architecture.png">
</picture>

[Getting in](#getting-in) · [Network](#the-network) · [IAM](#iam) · [Between teams](#between-teams) ·
[What may run](#what-may-run) · [Terraform pipeline](#the-terraform-pipeline) · [Trade-offs](#choices-and-their-price) ·
[What is missing](#what-is-missing) · [Run it yourself](#run-it-yourself)

## Getting in

<picture>
  <source media="(max-width: 600px)" srcset="docs/images/private-access-phone.png">
  <img alt="Reaching the private Kubernetes API takes four steps: sign-on, a VPN rule, a security group and an EKS access entry. A table shows how far five kinds of people and systems get" src="docs/images/private-access.png">
</picture>

The part I like most is the last lock. EKS normally makes whoever creates a cluster an administrator inside it, and that is
easy to miss. Here the creator is the pipeline, and it gets nothing.

One honest limit: someone with full rights in AWS could add themselves to that list. AWS records it, but it is possible.

From outside, a public DNS server gives only private addresses for the parts that matter
([saved output](docs/runbooks/evidence/2026-12-23/network/public-dns.txt)):

```text
Kubernetes API         private only: 10.0.16.66, 10.0.45.29
ArgoCD                 private only: 10.0.8.111, 10.0.8.163, 10.0.8.4
PostgreSQL             private only: 10.0.6.115
```

## The network

<picture>
  <source media="(max-width: 600px)" srcset="docs/images/network-phone.png">
  <img alt="Four kinds of subnet: public and internal load balancer subnets on top, private subnets with the cluster in the middle, and database subnets without a route to the internet at the bottom" src="docs/images/network.png">
</picture>

- **The database has no route out.** Not a blocked one. There is none.
- **The internal load balancer has its own subnets.** Network rules allow it by address range. If it shared a range with
  pods, the same rule would let those pods in too.
- **Private subnets are large.** Every pod takes an address, and running out is painful to fix later.

More detail: [every zone, address range and security group](docs/images/network-detail.png).

## IAM

<picture>
  <source media="(max-width: 600px)" srcset="docs/images/iam-phone.png">
  <img alt="How a pod gets temporary AWS credentials, and the limit on six roles" src="docs/images/iam.png">
</picture>

Karpenter is the best example. It adds machines when pods need room and
removes them afterwards, which is a dangerous right. It may only do that to machines
that carry this cluster's tag, and the only role it can hand to a machine is the node role.

This is the rule for stopping machines, from
[`controller_role.tf`](terraform/modules/karpenter/controller_role.tf). Without the tag, AWS refuses
(shortened):

```hcl
sid     = "DeleteOwnInstances"
actions = ["ec2:TerminateInstances", "ec2:RebootInstances", "ec2:DeleteLaunchTemplate"]

condition {
  test     = "StringEquals"
  variable = "aws:ResourceTag/${local.cluster_tag}" # kubernetes.io/cluster/platform-dev
  values   = ["owned"]
}
```

More detail: [all the workload roles, with their conditions](docs/images/iam-detail.png).

## Between teams

<picture>
  <source media="(max-width: 600px)" srcset="docs/images/network-policies-phone.png">
  <img alt="Network policies of one application: three ways in and six ways out, with the refused ones in red" src="docs/images/network-policies.png">
</picture>

This is what a running pod gets when it tries
([saved output](docs/runbooks/evidence/2026-12-23/network/pod-side-doors.txt)):

```text
web -> Kubernetes API, private address 10.0.45.29     BLOCKED (no connection in 5 s)
web -> internal load balancer 10.0.8.111              BLOCKED (no connection in 5 s)
web -> node metadata 169.254.169.254                  BLOCKED (no connection in 5 s)
web -> public HTTPS (public.ecr.aws)                  CONNECTED
```

The internal load balancer has a second lock: its security group accepts only the VPN. Grafana has no network policy, and
it cannot connect either. A laptop on the VPN can ([saved output](docs/runbooks/evidence/2026-12-23/network/internal-balancer.txt)).

More detail: [every allowed path and the rule behind it](docs/images/network-policies-detail.png).

## What may run

A team asks for a place with one short file. This is the top of a
[real one](https://github.com/shravanbotuku/eks-platform-gitops/blob/main/tenants/team-lending/loan-portal.yaml), for the
public part of the sample loan application:

```yaml
team: team-lending
app: loan-portal
exposure: external
size: medium
```

From it the team gets a namespace with a quota, the network rules above, the strictest pod security level and an ArgoCD
project that accepts only its own repositories. Nobody has to remember to add them. After that, Kyverno
checks what the team deploys against seven written policies. A bad change is refused
([first](docs/runbooks/evidence/2026-12-23/network/policy-refusals.txt) and
[second](docs/runbooks/evidence/2026-12-23/kyverno-refusal.txt) saved output):

```text
Policy restrict-service-types failed: Only ClusterIP Services are allowed; expose an app through an Ingress.
Policy disallow-latest-tag failed: Use an image with a fixed tag or a digest, not latest and not untagged.
```

More detail: [the four gates in order](docs/images/admission.png) · [how nodes come and go](docs/images/compute.png).

## The Terraform pipeline

| | On a pull request | After the merge |
|---|---|---|
| **Role** | Read only | Changes AWS |
| **AWS accepts it only if GitHub says** | `repo:<this repo>:pull_request` | `repo:<this repo>:environment:dev` |
| **How it starts** | By itself, one plan for each changed layer | By hand, from `main`, one layer at a time |
| **Result** | The plan, as a comment | A new plan is made and applied, with no pause to read it |

GitHub holds no AWS keys. It also cannot reach the cluster, so an engineer applies the ArgoCD layer over the VPN, and again
when its settings change. The other platform services and the applications ArgoCD pulls from git by itself.

More detail: [both roles and the seven layers](docs/images/terraform-delivery.png) ·
[the start-up order, with times](docs/images/startup.png).

**Upgrades** go the same way. The versions of Kubernetes, the node image, the add-ons and the charts are all fixed in code,
so an upgrade is a pull request. Nodes are then replaced one at a time.

## Choices and their price

| I chose | Instead of | Because | What it costs |
|---|---|---|---|
| A private API | A public one with an address list | It cannot be reached from the internet | Everyone needs the VPN, and CI cannot install ArgoCD |
| EKS access entries | The `aws-auth` ConfigMap | Access is in Terraform, and the creator gets none | One more thing to set up before the first `kubectl` |
| Pod Identity | IRSA | One trust policy for every role | An agent on every node |
| Network policies | A service mesh | Enough to separate teams, with little to run | No encryption or identity between services |
| ArgoCD pulling from git | A pipeline running `kubectl` | No pipeline needs a way into the cluster | One more thing to run |
| Own Terraform modules | Community modules | I can explain every line, and 51 tests cover them | More code to look after |

## What went wrong while building it

- **The nodes were full and mostly idle.** Karpenter allowed 8 to 11 pods per node, so four nodes ran out of slots with most
  of their CPU free. Setting the limit by hand turned four nodes into two.
- **Karpenter bought an `m1.small`.** It never joined the cluster. Old generations are now excluded.
- **One apostrophe stopped the database.** AWS does not accept it in a security group rule, and only says so during the
  apply. There is a test for it now.
- **MFA was on, but not always asked for.** The sign-in log showed some sign-ins with only a password. I changed the
  setting to ask every time ([log](docs/runbooks/evidence/2026-12-23/network/sign-in-mfa.txt)).
- **The internal load balancer was open to the whole network.** The obvious fix, allowing the VPN's addresses, would have
  let pods in too: VPN traffic arrives from the same subnets. The rule names the VPN's security group instead.

The full list is in the [build log](docs/runbooks/rebuild-log.md).

## What is missing

This is `dev`, in one AWS account. Before a company runs on it:

| Gap | Why it matters |
|---|---|
| The Terraform apply role is an AWS administrator | A bad change that reaches `main` can do anything. It should be split, with one AWS account per environment |
| No second person has to approve a change | I work alone here. A team should require a review |
| The apply makes a new plan that nobody reads first | It can differ from the plan in the pull request. It should stop and wait for a yes |
| No Kubernetes version upgrade has been tried yet | The first one should happen here, not on a cluster people depend on |
| Everyone on the VPN reaches the same network | Access should depend on the person's group |
| The platform's own tools have fewer rules than the applications | Pod security and deny-by-default should cover them too |
| Pods may call any public HTTPS address | Stolen data would have a way out |
| No encryption between services, no signed images | Both are usual requirements in regulated companies |

Written as `prod` settings but never applied: a NAT gateway per zone, a standby database, 30 days of backups instead of 1,
deletion protection, 90 days of logs and a third system node.

It is built to the kind of controls a regulated company needs. It is not certified, and I do not claim that it is.

## Repositories

This one builds AWS and installs ArgoCD. [`eks-platform-gitops`](https://github.com/shravanbotuku/eks-platform-gitops) holds
everything inside the cluster. The sample applications that run on it live in their own repositories and are not the subject
here.

```text
terraform/
├── bootstrap/   state bucket and GitHub roles, once per account
├── network/     VPC, subnets, NAT, firewall, flow logs
├── cluster/     EKS, system nodes, add-ons, the AWS side of Karpenter
├── argocd/      ArgoCD and the one application that starts all the others
├── database/    PostgreSQL, with one sign-in per service
├── registry/    one image repository and one push role per service
├── dns/         the environment's zone and certificate, kept between rebuilds
└── modules/     every module is written here, none from the registry
```

Most folders have settings for `dev`, `qa` and `prod` in `params/`. `registry` and `dns` have only `dev` so far, and only
`dev` has been applied.

## Run it yourself

The steps, in order, are in [docs/runbooks/rebuild.md](docs/runbooks/rebuild.md). You need an AWS account, a private
connection into the VPC such as a Client VPN (this repository does not create one), and preferably a domain.

| Layer, 23 December 2026 | Time |
|---|---|
| Network | 2 min 21 s |
| Cluster, 59 resources | 14 min |
| ArgoCD to all platform services synced | 9 min 29 s |
| Database | about 11 min, and the first run failed on its last rule |

It costs about $0.50 an hour with the VPN, roughly $350 for a month (an estimate from list prices). It is made to
be taken down and rebuilt, so it costs money only while it runs.

The reasons behind the design, with 23 recorded decisions, are in [docs/architecture.md](docs/architecture.md).

## License

[MIT](LICENSE)
