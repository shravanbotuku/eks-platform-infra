# database root

PostgreSQL on Amazon RDS for loan-review. loan-portal stores nothing, so it has no database.

| Resource | Purpose |
|---|---|
| RDS instance `platform-<env>-loan-review` | PostgreSQL 18, private, encrypted, only encrypted connections |
| One IAM role per service (`api`, `audit`) | Lets the service's pods sign in as their own database user, without a password |
| Security group | Lets in the cluster and, where switched on, the Client VPN |
| Secret `platform/<env>/loan-review/database/admin` | The administrator login, the only password |
| KMS key | Encrypts the disk, backups and logs |
| Log group | Who connected and when. Statements are not logged, because they could contain personal data |

## How a service signs in

1. Every pod of the service runs with the service's own Kubernetes service account. EKS Pod Identity gives that service
   account an IAM role, so 2 pods or 20 pods work the same way.
2. The role may do one thing: sign in to this database, as the user with the service's name.
3. The service asks AWS for a token and uses it in place of a password. A token can start a connection for 15 minutes;
   a connection that is already open stays open.

There is no service password to store, leak or change.

## How a database administrator signs in

Set `vpn_security_group_name` to the Client VPN's security group (on in dev). Then, connected to the VPN:

```bash
export AWS_PROFILE=lab-admin
host="$(aws rds describe-db-instances --region us-east-1 --db-instance-identifier platform-dev-loan-review \
  --query 'DBInstances[0].Endpoint.Address' --output text)"
curl -sS -o rds-ca.pem https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem
PGPASSWORD="$(aws rds generate-db-auth-token --region us-east-1 --hostname "$host" --port 5432 --username dba)" \
  psql "host=$host dbname=loan_review user=dba sslmode=verify-full sslrootcert=rds-ca.pem"
```

DBeaver and pgAdmin work too: use the token as the password. The VPN alone gives no access: the AWS role also needs
`rds-db:connect` for the user `dba`. An administrator role such as `lab-admin` already has it. Give it to few people:
`dba` reads all data and can give itself the rights of a service user.

## Users inside PostgreSQL

This root creates the server, an empty database and the administrator. The users `api`, `audit` and `dba` must also exist
inside PostgreSQL and be granted `rds_iam`. That needs a connection from inside the VPC, so a job in the cluster does it
with the administrator login (`platform/database` in the gitops repository). It starts after the `argocd` root is applied
again, which tells the gitops repository where the database is.

Do not create such a user by hand as the administrator. PostgreSQL makes the creator a member of the new user, RDS then
treats the administrator as an IAM user too, and its password stops working. The job avoids this.

## Order

- **Apply** after `network`, `cluster` and, if `vpn_security_group_name` is set, the Client VPN: run the `terraform-apply`
  workflow, root `database`. Creating the server usually takes several minutes.
- **Destroy** before the Client VPN and `cluster`. AWS does not delete the VPN's security group while this one refers to it.

**New administrator password:** raise `admin_password_version` by one and apply. Do the same if an apply stops after the
server exists but before the secret is written.

## Cost

| Item | dev |
|---|---|
| `db.t4g.micro`, one zone | $0.016 an hour |
| 20 GB disk | $2.30 a month, about $0.003 an hour |
| KMS key and one secret | $1.40 a month, about $0.002 an hour |
| **Total while it runs** | **about $0.021 an hour** |

IAM sign-in is free. Prices for us-east-1, checked in December 2026. After a destroy nothing remains: no snapshot in dev,
and the key is free once it is scheduled for deletion. In prod the settings keep a standby and refuse deletion.
