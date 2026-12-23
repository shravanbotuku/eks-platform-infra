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
| 5, ArgoCD apply and add-on sync, monitoring still settling | 2026-12-23, about 10:15 UTC | about 10:26 UTC |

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

