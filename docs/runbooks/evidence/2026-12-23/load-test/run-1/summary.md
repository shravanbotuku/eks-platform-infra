# Load test, 2026-12-23, 14:35 to 14:53 UTC

Traffic came from one pod inside the cluster, so it did not pass the firewall or the load balancer. Read-only mix:
60% home page, 20% application form, 20% status lookups of unknown ids (404 expected; these also reach status-api,
the loan-review api and the database).

| Phase | Requests | Failed | p50 | p95 | p99 |
|---|---|---|---|---|---|
| 5/s, 60 s | 299 | 0 | 1.9 ms | 13.4 ms | 1045 ms |
| 100/s, 180 s | 17,999 | 0 | 1.4 ms | 7.1 ms | 11.6 ms |
| 250/s, 240 s | 59,999 | 0 | 1.3 ms | 6.5 ms | 9.6 ms |
| 5/s, 60 s | 299 | 0 | 1.2 ms | 6.8 ms | 22.2 ms |
| Total | 78,596 | 0 | | | |

- 14:36:32 load rose to 100/s. 14:37:14 the autoscaler asked for a third web pod. 14:37:18 it was ready (46 s after the rise).
- 14:43:32 the heavy load ended. 14:48:46 web went back to 2 pods (5 min 14 s later).
- Public site, checked from outside about every 6 s: 166 of 166 answered 200, average 1.01 s, slowest 1.32 s.

## Found
- web reached its limit of 3 pods and stayed at about 105 to 130% of its CPU request (target 70%) at 250/s.
- Karpenter added no node: the new pod fitted on an existing one. Node scaling is NOT proven by this test.
- status-api work was uneven: 0.065 cores on one pod, 0.010 on the other. Likely long-lived connections; not confirmed.
- loan-review api, a single pod, was at about 70% of its CPU request.
- One request in the first 10 seconds took 5.0 s and at least one other about 1 s. Cause not found.

## Cross-check
Prometheus, 10 minutes to 14:45: about 81,500 requests on web, against 78,596 from the generator. Prometheus estimates
increases, and its figure also includes the outside checks.

## Graphs (Grafana, times in IST)

- grafana-requests-per-second.jpg
- grafana-web-pods.jpg
