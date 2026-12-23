# Security controls, checked from inside the running platform, 2026-12-23

Each control was tested read-only from inside the real dev pods: a TCP connect that should fail, or an
environment read. Nothing was written, and no data was touched. This checks that the controls hold; it is
not a full break-in simulation.

| What an attacker in the public web pod would try | Control | Result |
|---|---|---|
| Call the Kubernetes API with the pod's token | No token mounted | No token (`automountServiceAccountToken=false`) |
| Connect straight to the database | Default-deny egress; only api and audit may reach it | Blocked |
| Reach the internal loan-review api | Default-deny egress | Blocked |
| Get AWS credentials from the identity agent | No network route, no AWS role | Blocked; no AWS/secret variables in its environment |

The segmentation is selective, not a broken network: `applications-api`, which is allowed to, reached the
loan-review api on the same call that `web` was refused.

## Mapped to the questions an auditor asks

- **Least privilege / access control:** the public pod has no cluster token, no AWS role, and no path to the
  database or internal services. Only the two services that need the database can reach it.
- **Audit trail:** events are stored by a separate service under its own database user. The api still supplies the
  content of each event, and the reviewer name is free text, so this does not prove who made a decision.
- **Encryption and exposure:** the database is private and encrypted and the cluster API is private (read from the
  configuration, not tested here). The firewall in front of the public site blocks SQL injection and alerts
  (tested separately today).

Wording: **built to regulated controls, with evidence.** Not "compliant": only an auditor can say that.

## Not tested here

- A full attacker moving from one foothold to the next.
- Controls that depend on a person (reviewing a pull request, approving an apply).
- Staff authentication: there is no staff login yet; staff access is over the VPN only (a known limit).
