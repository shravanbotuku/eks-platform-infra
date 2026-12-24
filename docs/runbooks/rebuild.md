# Rebuild the dev environment

How to bring the whole platform up, prove it works, and remove it again.

> Both directions were run on 23 December 2026: see the [log](rebuild-log.md) for timings and what broke. Where a step
> behaves differently, fix the runbook in the same session.

Commands are for Git Bash. Repositories are cloned side by side. "Run the workflow" means: GitHub, the repository,
**Actions**, pick the workflow, **Run workflow** on `main`.

## Cost

Estimates from [architecture.md](../architecture.md#14-cost-estimate-verified-against-current-prices-before-any-apply)
and the Client VPN repository (us-east-1 list prices). Check them again before you apply.

| What | Per hour |
|---|---|
| Platform, including the database | about $0.31 to $0.34 |
| Client VPN, two endpoints, one connection | about $0.26 ($0.21 with nobody connected) |
| **Everything up** | **about $0.57 to $0.60** |

Left on for a month that is roughly $430. **Take it down at the end of every working day**,
finished or not, and bring it up again the next day. Digests already merged stay in git, so those services come back;
database data does not survive. Between sessions about $0.50 a month
remains for the DNS zone, a few cents for images, and $0.40 a month for each hand-made secret you keep.

## Before the day

Do these one or two days early. None of them starts the hourly cost.

### 1. DNS

1. Run `terraform-apply`: environment `dev`, root `dns`.
2. Copy the four `name_servers` from the run. In Cloudflare, add four `NS` records named `lab` with those values.
   Do it soon: ACM stops trying to validate after 72 hours.
3. Check that both work:

```bash
powershell -NoProfile -Command "Resolve-DnsName lab.shravanbotuku.dev -Type NS -Server 1.1.1.1"
```

```bash
aws acm list-certificates --region us-east-1 --query 'CertificateSummaryList[].[DomainName,Status]' --output table
```

The certificate must show `ISSUED`. Apply `dns` before `cluster`: the cluster root only creates the ExternalDNS role
when it finds the zone.

### 2. The two hand-made secrets

Create the GitHub OAuth app and its secret as in [terraform/argocd](../../terraform/argocd/README.md#sign-in-with-github).
Then the Grafana login:

```bash
aws secretsmanager create-secret --region us-east-1 --name platform/dev/grafana/admin --secret-string "{\"admin-user\":\"admin\",\"admin-password\":\"$(openssl rand -hex 24)\"}" --query Name --output text
```

Without the Grafana secret the applications are not installed. Without the GitHub one, monitoring is not installed
either: ArgoCD waits for each wave to be healthy.

### 3. Image digests

Digests are set during the bring-up, one service at a time. Every push to a service's `main` leaves an image tagged `git-<commit>`. Get the digest of each service's newest one
(repeat for all six):

```bash
repo=loan-review-api; sha="$(git -C ../$repo rev-parse origin/main)"; aws ecr describe-images --region us-east-1 --repository-name $repo --image-ids imageTag=git-$sha --query 'imageDetails[0].imageDigest' --output text
```

Run `git fetch` in the service repository first. The value goes in `image.digest` in `<service>/values-dev.yaml` of
`loan-portal-deploy` or `loan-review-deploy`, without a `tag` line. A service without a digest or tag fails to render;
that is on purpose.

### 4. Check the root Application is on

`terraform/argocd/params/dev/terraform.tfvars` has `create_root_application = true`.

## Bring it up

Stop at the first failed check. Each stage adds one layer, so a failure points at it. Write down the start and end
time of every step.

```bash
export AWS_PROFILE=lab-admin
aws sso login
```

### Stage 1: platform

| Step | Do | Check |
|---|---|---|
| 1 | `terraform-apply`, root `network` | The run is green |
| 2 | `terraform-apply`, root `cluster` | The run is green |
| 3 | In `terraform-aws-client-vpn-sso`: `terraform-apply`, root `vpn` | The run is green |
| 4 | Connect the VPN (below) | `kubectl get nodes` shows 2 nodes `Ready` |
| 5 | `scripts/argocd.sh dev apply` | Applications appear |

```bash
cd ../terraform-aws-client-vpn-sso
scripts/get-client-config.sh client-vpn-dev platform
```

Import the file in the AWS VPN Client, connect, then:

```bash
aws eks update-kubeconfig --region us-east-1 --name platform-dev
kubectl get nodes
```

After step 5, wait until the platform Applications are `Synced` and `Healthy`. The six services show `Unknown` until
stage 2 gives them an image. There is no database Application yet.

```bash
kubectl -n argocd get applications
kubectl get nodeclaims
```

Then open ArgoCD at `https://argocd.lab.shravanbotuku.dev` (VPN on) and sign in with GitHub.

### Stage 2: loan-portal, one service at a time

For `applications-api`, then `status-api`, then `web`: set the digest, merge the pull request, and wait until the
Application is `Synced` and `Healthy` before the next one. Record every failure in [rebuild-log.md](rebuild-log.md).

```bash
kubectl get pods -n loan-portal
kubectl get ingress -A
```

Then submit one loan application through the portal. The address of each web page is in the `HOSTS` column of the
ingress list. A call that needs `loan-review` can fail until stage 4.

### Stage 3: the database

| Step | Do | Check |
|---|---|---|
| 6 | `terraform-apply`, root `database` | The run is green |
| 7 | `scripts/argocd.sh dev apply` again | The plan changes only the root Application's values |
| 8 | Wait for the setup Job | The log ends without an error or a `dba does not get` warning |

```bash
kubectl -n database-setup logs job/loan-review-database-setup
```

### Stage 4: loan-review, one service at a time

For `decision-engine`, then `audit`, then `api`: set the digest, merge, and wait for `Ready` as in stage 2.

```bash
kubectl -n loan-review get pods
```

Then prove the database, in this order:

1. Submit an application, approve it, delete the `api` pod (`kubectl -n loan-review delete pod <name>`), and check the
   application is still there.
2. Sync `database-loan-review` again in ArgoCD. The second run must succeed, which shows the administrator's password
   still works.
3. Sign in as `dba` over the VPN, as in [terraform/database](../../terraform/database/README.md#how-a-database-administrator-signs-in).

The other checks are listed in the gitops repository: `docs/database.md`, `docs/platform.md` and
`docs/ingress-dns-secrets.md`.

## Evidence

Capture while it is up. Crop browser tabs, account IDs and email addresses out of screenshots. In copied output,
replace account IDs: `| sed -E 's/[0-9]{12}/<acct>/g'`.

- [ ] ArgoCD application list, all healthy
- [ ] The portal and the staff pages in a browser, with the certificate
- [ ] `kubectl get nodeclaims` while Karpenter has nodes, and again after they are removed
- [ ] A Grafana dashboard
- [ ] A pod refused by a Kyverno policy
- [ ] The setup Job log, and `dba` signed in
- [ ] Step timings, and what broke and how it was fixed

## Take it down

The order matters. Things the cluster created (load balancers, disks, Karpenter nodes) are not in Terraform state, so
remove them while the cluster can still clean up after them. Keep the VPN connected for steps 1 to 5.

**1 to 4. Run the cleanup script.** It stops ArgoCD from putting things back, then removes the load balancers and
their DNS records, the monitoring disks, the applications, the Karpenter nodes and their instance profile, and waits for each. It asks you to
type the environment name. If a step times out, fix the cause and run it again.

```bash
scripts/cluster-cleanup.sh dev
```

**5. Remove ArgoCD.** `terraform-destroy` refuses the `cluster` root until this is done.

```bash
scripts/argocd.sh dev destroy
```

**6. Destroy the rest, one at a time, in this order.**

| Order | Repository | Workflow | Root |
|---|---|---|---|
| 1 | `eks-platform-infra` | `terraform-destroy` | `database` |
| 2 | `terraform-aws-client-vpn-sso` | `terraform-apply`, action `destroy` | `vpn` |
| 3 | `eks-platform-infra` | `terraform-destroy` | `cluster` |
| 4 | `eks-platform-infra` | `terraform-destroy` | `network` |

The database and the VPN go first because their security groups refer to each other and to the cluster's. Disconnect
the VPN client before destroying `vpn`. Keep `dns` and `registry`.

**7. Check that nothing is left.** Both must report clean.

```bash
scripts/teardown-check.sh dev
```

```bash
cd ../terraform-aws-client-vpn-sso && scripts/teardown-check.sh client-vpn-dev platform-dev
```

**8. Afterwards.** Set `create_root_application = false` again if the next rebuild should start without it. Delete the
two hand-made secrets if you will not rebuild soon.

## If something goes wrong

| Symptom | Likely cause |
|---|---|
| `scripts/argocd.sh` says the API is unreachable | The VPN is not connected |
| No applications, monitoring missing | A secret from "The two hand-made secrets" is missing |
| One application `Unknown` with "image.digest or image.tag is required" | Its digest is not set in the deploy repository |
| `api` or `audit` not ready in stage 4 | The setup Job has not finished; read its log |
| `terraform-destroy` of `vpn` or `cluster` fails on a security group | The database is still there |
| `network` destroy fails on a subnet or VPC | A load balancer or node from the cluster is left; `teardown-check.sh` names it |

If you cannot finish, still run the cleanup script and then the destroys: a half-built environment costs
the same as a working one.
