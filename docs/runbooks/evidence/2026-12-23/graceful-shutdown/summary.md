# Restarting web while the public site is in use, 2026-12-23

Target: no failed public request. 4 requests a second for 3 minutes, from outside, through the firewall and the load
balancer. One restart of both web pods in each run. Between the runs: pods keep serving for 20 s before they stop, and
get 60 s in total (app chart, eks-platform-gitops PR 20).

| | Before, 15:58:51 UTC | After, 16:32:19 UTC |
|---|---|---|
| Requests | 688 | 687 |
| Failed | 16 (13 no answer in 5 s, 3 answered 502) | 0 |
| Median response | 729 ms | 728 ms |
| p95 response | 749 ms | 748 ms |

Response times are for answered requests, measured from one place with a new connection each time.

- Before: every failure started between 15:58:54.7 and 15:58:59.5. Kubernetes reported the rollout as successful.
- After: the old pods were told to stop at 16:32:19 and 16:32:21, while the check was running.

## Not proven

- One restart per run, at a low request rate.
- Scale-down, where the problem was first seen, and node loss were not repeated with the fix.

Files: `before.json`, `after.json` (every request), `rollout-events.txt`, `restart-check.mjs` (the checker).
