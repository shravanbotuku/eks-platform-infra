# addon-roles module

One IAM role per platform add-on that calls AWS, bound to its service account with EKS Pod Identity.

| Add-on | Service account | May do |
|---|---|---|
| AWS Load Balancer Controller | `kube-system/aws-load-balancer-controller` | Create and manage the load balancers and their security groups |
| External Secrets | `external-secrets/external-secrets` | Read secrets under `<project>/<environment>/` |
| ExternalDNS (only with a DNS zone) | `external-dns/external-dns` | Change records in the environment's own zone |

## The load balancer controller policy

`policies/aws-load-balancer-controller.json` is the policy the controller project publishes for the version the gitops
repository installs, v3.8.0, copied unchanged:
<https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v3.8.0/docs/install/iam_policy.json>

It is not edited, so an upgrade is one step: replace the file with the one for the new version and read the diff. It is
wider than the other two policies: most changes are limited to resources tagged by a load balancer controller, but some
actions, such as adding security group rules, apply to the whole account. It is written for the standard `aws` partition.
