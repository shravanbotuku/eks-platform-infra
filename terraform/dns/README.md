# dns root

The Route 53 zone an environment publishes its names in, and one wildcard certificate for them (ADR 22).

| Resource | Purpose |
|---|---|
| Public hosted zone, `lab.shravanbotuku.dev` for dev | ExternalDNS writes the application records here |
| CAA record | Only Amazon may issue certificates for this zone |
| ACM certificate, `*.<zone>` and `<zone>` | HTTPS on both load balancers |
| Validation record | Proves ownership to ACM and renews the certificate |

## Why a separate zone, and its own root

- ExternalDNS gets an IAM role that can edit this one zone. The main domain, with the personal website, stays out
  of its reach, and no DNS token is stored anywhere.
- AWS gives a zone new name servers each time it is created. If it were destroyed with the network, the manual NS
  record would have to be changed after every rebuild. So this root is kept between rebuilds.

## Do I need this root?

It is optional. If you use it, apply it before `cluster`, which looks for the zone and gives ExternalDNS its role.
If the cluster already exists, apply `cluster` again afterwards.

| You have | What to do | What you get |
|---|---|---|
| A domain, at any DNS provider | Set your own `zone_name` and apply this root. The domain itself stays where it is; only one sub-domain is delegated | HTTPS addresses such as `https://argocd.lab.example.com` |
| No domain | Skip this root, and remove the environment from `domains` in the gitops `root/values.yaml` | The same platform and applications, without load balancers or public addresses. Open them with `kubectl port-forward` |

Without a domain there is no HTTPS address because ACM issues certificates only for a domain you own.

## Apply

1. Run the `terraform-apply` workflow, root `dns`, environment `dev`.
2. The run shows the output `name_servers`. At the DNS host of the parent domain, add one NS record for the zone
   name (`lab`) with those four values. This is done once.
3. The certificate changes to `Issued` after ACM sees its record. Do step 2 soon: ACM stops trying after 72 hours.

   ```bash
   aws acm list-certificates --region us-east-1 --query 'CertificateSummaryList[].[DomainName,Status]' --output table
   ```

## qa and prod

They have no zone, like in the gitops repo. To add one, create `params/<env>/terraform.tfvars` with its own
`zone_name` and add the same name under `domains` in the gitops `root/values.yaml`.

## Cost

About $0.50 a month for the zone. The certificate is free.
