# Rebuild log

What broke while bringing the platform up, written at the time it happened. Only things seen in a real run. Replace
account IDs and cut email addresses from copied output. An expected state, such as a service without a digest yet, is
not an entry.

## Timings

| Step | Started | Ended |
|---|---|---|
| 1, network (workflow run) | 2026-12-23 09:17:01 UTC | 09:19:22 UTC |
| 2, cluster (workflow run, 59 resources) | 2026-12-23 09:21:56 UTC | 09:35:56 UTC |
| 3, vpn (first run failed, then re-run) | 2026-12-23 09:53:20 UTC | 10:06:19 UTC |
| 5, root Application created to monitoring synced | 2026-12-23 10:16:57 UTC | 10:26:26 UTC |
| Stage 2, applications-api, merge to both pods ready (96 s) | 2026-12-23 12:14:57 UTC | 12:16:33 UTC |
| Stage 2, status-api, merge to both pods ready (167 s, includes a new node) | 2026-12-23 12:28:57 UTC | 12:31:44 UTC |
| Karpenter: second status-api pod created, new spot node, pod ready (51 s) | 2026-12-23 12:30:53 UTC | 12:31:44 UTC |
| Stage 2, web, merge to both pods ready (100 s) | 2026-12-23 12:36:40 UTC | 12:38:20 UTC |
| Stage 2, web, merge to load balancer active and DNS record present (at most 207 s) | 2026-12-23 12:36:40 UTC | 12:40:07 UTC |
| Stage 2, database (workflow run, failed on its last rule; the instance took 10 min 11 s) | 2026-12-23 12:28:49 UTC | 12:39:52 UTC |
| Stage 2, database, second workflow run after the fix (green) | 2026-12-23 12:50:10 UTC | 12:50:57 UTC |
| Stage 2, maxPods merged to all old nodes replaced (at most 5 min 38 s) | 2026-12-23 12:54:23 UTC | 13:00:01 UTC |
| Stage 2, database setup Job (users, schemas and rights) | 2026-12-23 13:05:38 UTC | 13:05:48 UTC |
| Stage 2, audit, merge to ready (70 s) | 2026-12-23 13:11:38 UTC | 13:12:48 UTC |
| Stage 2, api, merge to ready (37 s) | 2026-12-23 13:12:26 UTC | 13:13:03 UTC |
| api pod deleted, replacement serving the same data (at most 16 s) | 2026-12-23 13:15:20 UTC | 13:15:36 UTC |
| Stage 2, decision-engine, merge to both pods ready (100 s, includes a new node) | 2026-12-23 12:47:43 UTC | 12:49:23 UTC |
| Load test, run 1 (web limited to 3 pods) | 2026-12-23 14:35:32 UTC | 14:44:32 UTC |
| Load test, run 2 (web limited to 6 pods) | 2026-12-23 15:35:32 UTC | 15:44:32 UTC |
| Teardown, database (workflow run) | 2026-12-23 20:26:47 UTC | 20:29:21 UTC |
| Teardown, vpn (workflow run) | 2026-12-23 20:30:21 UTC | 20:36:11 UTC |
| Teardown, cluster (workflow run) | 2026-12-23 20:36:41 UTC | 20:51:39 UTC |
| Teardown, network (workflow run) | 2026-12-23 20:51:58 UTC | 20:54:19 UTC |

## Problems

Copy this block for each one, newest last.

### <short title>

- **Stage and step:**
- **What I saw:**
- **Evidence:** the error line or log, or a screenshot file name
- **Cause:**
- **Fix:** with the pull request link

### VPN apply failed: the connection log stream already existed

- **Stage and step:** 1, step 3 (vpn apply), 2026-12-23
- **What I saw:** the apply failed after creating the security group and its rules.
- **Evidence:** `creating CloudWatch Logs Log Stream (connections): ResourceAlreadyExistsException: The specified log stream already exists`
- **Cause:** most likely late log delivery. The last destroy (2026-12-20) removed the stream and finished at 17:54 UTC;
  the stream that was left was created at 17:56 UTC and received events until 19:00 UTC. The log group is kept between
  rebuilds, so the stream stayed and was not in Terraform state.
- **Fix:** deleted the leftover stream with `aws logs delete-log-stream`, then re-ran the apply, which succeeded. A
  permanent fix in the VPN repository is still to do.

### Karpenter chose very old instance types

- **Stage and step:** 1, step 5 (ArgoCD installs the add-ons), 2026-12-23
- **What I saw:** new spot nodes were `m1.small` and `t2.small`. The `m1.small` never registered as a node.
- **Evidence:** `kubectl get nodeclaims`: `general-wgtr5 m1.small spot Unknown` after more than 3 minutes
- **Cause:** the NodePool limited category and size but not generation. That `m1` cannot boot the node image is the
  likely reason; EC2 gives no console output for this type, so it is not confirmed.
- **Fix:** require instance generation above 2 in the NodePool (gitops repository).

### Two services pointed at an image that does not exist

- **Stage and step:** 1, step 5, 2026-12-23
- **What I saw:** `applications-api` and `api` went to `ErrImagePull`.
- **Evidence:** `Failed to pull image ".../loan-portal-applications-api:0.1.0": ... NotFound`
- **Cause:** their values files still had the placeholder `tag: "0.1.0"`. CI tags images `git-<commit>`.
- **Fix:** set `image.digest` and remove the tag, one service at a time.

### The root Application never reached Synced

- **Stage and step:** 1, step 5, 2026-12-23
- **What I saw:** `root` was `Healthy` but stayed `OutOfSync` on one resource, `Application/kyverno-policies`.
- **Evidence:** the live object has no `spec.source.directory`; the template sets `directory: {recurse: false}`
- **Cause:** `recurse: false` is the default, so it is dropped when the object is stored and always differs from git.
- **Fix:** remove the block (gitops repository).

### Grafana was restarted once on every first start

- **Stage and step:** 1, step 5, 2026-12-23
- **What I saw:** the `grafana` container showed one restart each time its pod was created, then ran normally.
- **Evidence:** `Container grafana failed liveness probe, will be restarted`; exit code 1 after 2 min 34 s, not an
  out-of-memory kill
- **First fix, not enough:** wait 240 s before the first liveness check. No restart, but the new pod took 4 min 54 s
  to become ready.
- **Cause:** the 256 MiB memory limit. Usage sat at the limit, 18.6 GB was read from disk in the first five minutes and
  tasks stalled on I/O for 169 s: Grafana kept dropping and re-reading its own files.
- **Fix:** request 256 MiB, limit 512 MiB, and remove the probe delay (gitops repository).
- **Result:** the new pod was ready in 32 s instead of 4 min 54 s, with no restart. About 2 minutes after start it had read
  1.1 GB from disk instead of 18.6 GB (measured at 5 minutes before) and stalled on I/O for 9 s instead of 169 s.
- **What the graph showed later:** after the first fix the pod was `Healthy`, yet it read up to about 130 MB/s from disk
  for roughly 45 minutes, until the memory fix. A green status did not mean the problem was gone.
  See `evidence/2026-12-23/grafana-disk-reads-before-after.jpg`.

### ArgoCD does not show the pods of an application

- **Stage and step:** 2, 2026-12-23
- **What I saw:** the resource tree of a service stops at the Deployment, so a failed image pull is not visible there.
- **Evidence:** `evidence/2026-12-23/argocd-loan-review-api-degraded.jpg`; the AppProject allows seven kinds, without
  ReplicaSet and Pod
- **Cause:** most likely that allow list, which also hides kinds it does not name. Not confirmed yet.
- **Fix:** open. Allowing Pod would show pods, but would also let a team deploy bare pods from git.

### One apostrophe failed the database apply

- **Stage and step:** 2, database, 2026-12-23
- **What I saw:** the database was created, then the rule that lets the cluster in was refused.
- **Evidence:** `evidence/2026-12-23/database-rule-description.txt`
- **Cause:** the rule description said "the cluster's nodes". AWS does not allow an apostrophe there. The plan and the
  module tests passed, because only AWS checks those characters, at apply.
- **Fix:** reworded the description, and added a module test that checks the characters. The test fails with the old text.

### The portal while loan-review was not deployed

- **Stage and step:** 2, web, 2026-12-23
- **What I saw:** an application sent from the public page got a clear error page (502) with a reference, not a crash.
- **Evidence:** `evidence/2026-12-23/portal-review-down-502.jpg` and `request-id-trace.txt`: the reference on the page
  finds the same request in the logs of web and applications-api.
- **Cause:** expected, loan-review had no running service yet.
- **Fix:** none needed. Repeat the same request once loan-review runs.

### The firewall let a simple SQL injection probe through

- **Stage and step:** 2, web, 2026-12-23
- **What I saw:** a Log4j-style header was blocked (403). A simple SQL injection query string was not (200).
- **Evidence:** `evidence/2026-12-23/web-deployed.txt`
- **Cause:** the web ACL has the common, known bad inputs and IP reputation rule groups and a rate limit, but not the
  separate AWS SQL injection group.
- **Fix:** added that group and an alarm (PR 33). Tested later the same day, see "The firewall let SQL injection through,
  now blocks it and alerts" below.

### Nodes were full by pod count while mostly idle

- **Stage and step:** 2, decision-engine, 2026-12-23
- **What I saw:** Karpenter reached its 8 vCPU limit with four small nodes, each with about 1.5 vCPU still free. The nodes
  allow only 8 or 11 pods each, and one slot was left.
- **Evidence:** `evidence/2026-12-23/nodes-full-by-pod-count.txt`
- **Cause:** the network add-on uses prefix delegation, which allows many more pods per node, but Karpenter does not take
  that into account and works out the limit from the network cards. The two system nodes, which it does not manage, allow 110.
- **Fix:** `maxPods: 30` in the EC2NodeClass (gitops repository, PR 18). Karpenter replaced four nodes with two, using 3 or 4 of 8 vCPU
  instead of 8. See `evidence/2026-12-23/nodes-after-max-pods.txt`.

### Replacement nodes could not start at first

- **Stage and step:** 2, 2026-12-23
- **What I saw:** Karpenter failed to launch a replacement node three times, then succeeded on the fourth try.
- **Evidence:** `evidence/2026-12-23/nodes-after-max-pods.txt`
- **Cause:** a replacement starts before the old node stops, and the old nodes already used the whole spot quota of the account.
- **Fix:** none needed. The new nodes came up as on-demand, and Karpenter swapped one for a cheaper spot node 3 minutes later. Lesson: keep the pool limit below the quota, or updates have no room.

### A broken pod kept its node from being emptied

- **Stage and step:** 2, 2026-12-23
- **What I saw:** `DisruptionBlocked: Pdb prevents pod evictions (loan-review/api)`. That pod never started, its image does not exist.
- **Cause:** by default a disruption budget also protects pods that are not ready.
- **Fix:** `unhealthyPodEvictionPolicy: AlwaysAllow` in the app chart (gitops repository, PR 19).

### The first database connection of each service fails

- **Stage and step:** 2, audit and api, 2026-12-23
- **What I saw:** both services logged one failed connection at start, waited, and connected on the second try.
- **Evidence:** `evidence/2026-12-23/first-database-connection-fails.txt`
- **Cause:** not found yet. The database log shows that it accepted each of these first sign-ins
  (`database-sign-in.txt`), so the network path and the IAM sign-in worked. The service then failed to read the reply.
- **Fix:** none needed. The services retry and only report ready once the database answers.

### AWS took a spot node back

- **Stage and step:** 2, running, 2026-12-23. Not planned.
- **What I saw:** at 13:20:01 UTC AWS announced it was taking one of the two worker nodes back.
- **Evidence:** `evidence/2026-12-23/spot-interruption.txt`
- **Cause:** normal for spot capacity.
- **Fix:** none needed. Karpenter launched a replacement 5 seconds later, and all loan-portal and loan-review pods were
  ready again at 13:20:52. Every service kept at least one ready pod. The portal home page answered 200 when checked once.

### The web pod limit was too low for the load test

- **Stage and step:** 2, load test, 2026-12-23
- **What I saw:** at 250 requests a second, web reached its limit of 3 pods and averaged 112% of its CPU request
  (target 70%). No request failed.
- **Evidence:** `evidence/2026-12-23/load-test/comparison.md`
- **Cause:** the limit was a starting value, not a measurement.
- **Fix:** limit raised to 6 pods (loan-portal-deploy, PR 8). In the second run web used 6 pods and averaged 67%.

### A public request was lost when pods were removed

- **Stage and step:** 2, load test run 2, 2026-12-23
- **What I saw:** 2 seconds after the autoscaler took web from 5 pods to 2, one check of the public page got no answer
  and gave up after 5 seconds. The other 161 checks in that run were answered.
- **Evidence:** `evidence/2026-12-23/load-test/run-2/load-balancer-log.txt`: status 460, sent to `10.0.39.117`, a pod
  that had just been removed
- **Cause:** a pod stops as soon as it is told to, while the load balancer still sends it requests for a moment.
- **Fix:** the pod keeps serving for 20 s before it stops (app chart, gitops repository, PR 20).
- **Result:** restarting web under steady public traffic failed 16 of 688 requests before the fix and 0 of 687 after
  it. See `evidence/2026-12-23/graceful-shutdown/summary.md`. The scale-down itself was not repeated.

### Losing the node that held both web pods did not drop a request

- **Stage and step:** 2, resilience test, 2026-12-23
- **What I saw:** the spot instance holding both web pods, both loan-review api pods, the only audit pod and Prometheus
  was terminated through AWS. 590 public checks over the next minutes, 0 failed. Every service was fully back in about
  58 seconds; a replacement node was usable at about 41 seconds.
- **Evidence:** `evidence/2026-12-23/node-loss/summary.md`, `result.json`, before/after screenshots.
- **Cause:** AWS announced the termination, so Karpenter moved the pods in order while the old ones kept serving. The
  20 s shutdown wait probably helped; this was not tested without it.
- **Limit:** a sudden crash gives no warning and was not tested. audit has one pod and was interrupted for about 55 s.
  Some services still keep both pods on one node, because the chart only prefers to spread them.

### All loan data was deleted and restored from the backup

- **Stage and step:** 2, recovery test, 2026-12-23
- **What I saw:** the application's own database user deleted all 42 applications and the decision. Restoring to the
  moment before the delete, into a second database, brought back every row and column, including one application sent
  seconds before the delete. Total time delete to data back: 27 min 18 s (5 min 45 s waiting for the backup to catch up,
  20 min 43 s for AWS to create the second database, 34 s to compare and copy back).
- **Evidence:** `evidence/2026-12-23/data-restore/summary.md`, `timeline.txt`, the before/after checksums. No service
  lost a pod during the restore (`grafana-pods-stayed-ready.jpg`).
- **Limit:** the delete was planned, so recovery started at once; backups are kept 1 day and there is no standby; this
  does not test losing the region or the account. The audit trail was untouched (separate service, own database user).

### The firewall let SQL injection through, now blocks it and alerts

- **Stage and step:** 2, security test, 2026-12-23
- **What I saw:** ten classic SQL injection attempts on the public status page all passed the firewall (the application
  refused them). After adding the AWS managed SQL injection rules, all ten were blocked (403) and eight ordinary
  applications still went through. A CloudWatch alarm emailed within the same minute, 92 s after the first attempt.
- **Evidence:** `evidence/2026-12-23/sql-injection/summary.md`, `before.txt`, `after.txt`, `real-customers.txt`,
  `alert-email.txt` (PR 33).
- **Limit:** form submissions (POST) and rule-evasion attempts were not tested.

### The public pod is boxed in: controls checked from inside

- **Stage and step:** 2, security test, 2026-12-23
- **What I saw:** read-only checks from inside the real public web pod. It had no Kubernetes API token, and could not
  reach the database (5432), the internal loan-review api (80), or the EKS Pod Identity agent, and had no AWS or secret
  variables in its environment. The allowed path still worked: applications-api reached the loan-review api on the same
  call web was refused.
- **Evidence:** `evidence/2026-12-23/security/checks.txt`, `summary.md`.
- **Limit:** this checks the controls hold; it is not a full attacker moving from one foothold to the next, and it does
  not cover controls that depend on a person (pull-request review, apply approval) or staff login (none yet; VPN only).

### The cleanup script got stuck on the monitoring namespace

- **Stage and step:** teardown, steps 1 to 4 (cluster cleanup), 2026-12-23
- **What I saw:** the `monitoring` namespace stayed in `Terminating` for about 6 minutes, until it was released by hand.
- **Evidence:** `Some content in the namespace has finalizers remaining: monitoring.coreos.com/status-cleanup in 2 resource instances`
- **Cause:** the script deleted the whole namespace at once. The operator that has to release the Prometheus and
  Alertmanager objects runs in that namespace and was deleted before them.
- **Fix:** removed the two finalizers by hand. The script now deletes both objects first, while the operator is running, and
  removes the finalizer itself if the operator is already gone. Tested with stand-in commands, not yet on a real cluster.

### Karpenter's instance profile was left behind

- **Stage and step:** teardown, final check, 2026-12-23
- **What I saw:** `teardown-check.sh` listed one instance profile after everything else was gone. It is free.
- **Cause:** Karpenter creates it for its node class. The script deleted the node pool but not the node class.
- **Fix:** the script now deletes the node class last, so Karpenter can remove the profile. Not yet tested on a real cluster.

## What was proven

- The staff site, ArgoCD, Grafana, the Kubernetes API and the database resolve to private addresses only, asked from a
  public DNS server (`network/public-dns.txt`).
- The internal load balancer accepts only the VPN: Grafana's pod, which has no network policy, could not connect, and a
  laptop on the VPN could (`network/internal-balancer.txt`).
- An application went from the public page through scoring and staff approval back to the public status page, with an
  audit trail (`portal-application-received.jpg`, `staff-queue.jpg`, `staff-approved.jpg`, `portal-status-approved.jpg`).
- The application survived deleting the only api pod (`data-survives-restart.txt`).
- api and audit signed in to PostgreSQL as themselves over TLS 1.3, with no password set (`database-sign-in.txt`).
- All 18 ArgoCD Applications were Synced and Healthy (`argocd-all-healthy.txt`).
- web scaled on CPU from 2 to 6 pods and back, with 78,595 requests from inside the cluster and none failed
  (`load-test/comparison.md`). This did not test the firewall, the load balancer or adding nodes.
- Both web pods were replaced under steady public traffic with no failed request (`graceful-shutdown/summary.md`).
- Terminating the node that held both web pods dropped no request in this test (`node-loss/summary.md`).
- All loan data was deleted and fully restored from the AWS backup in 27 min 18 s (`data-restore/summary.md`).
- The firewall now blocks SQL injection and emails on a burst, without blocking ordinary applications
  (`sql-injection/summary.md`).
- From inside the public web pod there was no token, no route to the database or internal api, and no AWS credentials;
  the one allowed path still worked (`security/summary.md`).
