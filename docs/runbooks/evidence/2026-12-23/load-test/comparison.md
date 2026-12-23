# Load test, before and after, 2026-12-23

Same traffic both times (5, 100, 250, 5 requests a second, from one pod inside the cluster).
Between the runs: web limit raised from 3 to 6 pods, loan-review api changed from 1 pod to 2 to 4.

| | Run 1, 14:35 UTC | Run 2, 15:35 UTC |
|---|---|---|
| Requests sent by the generator | 78,596 | 78,595 |
| Failed | 0 | 0 |
| web pods at 250/s | 3 (its limit) | 6 (its limit) |
| web CPU at 250/s, % of request, target 70 | 112 | 67 |
| loan-review api pods | 1 | 2 |
| loan-review api CPU at 250/s, % of request | 70 | 48 |
| p95 at 250/s | 6.5 ms | 6.7 ms |
| p99 at 250/s | 9.6 ms | 10.6 ms |
| Public checks answered | 166 of 166 | 161 of 162 |
| Nodes added by Karpenter | 0 | 0 |

CPU figures are the average of the autoscaler readings over the last 2.5 minutes at 250/s (23 samples each).
Response times did not improve; they were already low. The gain is CPU headroom and no single api pod.

## Found in run 2: a request sent to a pod that had just been removed

- 15:48:53 the autoscaler took web from 5 pods to 2.
- 15:48:55 the public check started. It got no answer and gave up after 5 seconds.
- The load balancer log shows it was sent to 10.0.39.117, a web pod removed by that scale-down (status 460, no answer
  from the target). The next check succeeded.
- Cause: a pod stops as soon as Kubernetes tells it to, while the load balancer still sends it traffic for a moment.
  The app chart has no delay before stopping. The same can happen on every deployment and node replacement.

## Not proven

- Node scaling: every new pod fitted on the existing nodes.
- Capacity from the internet: this traffic skipped the firewall and the load balancer.
- Cause of the slow requests (1 to 5 s) in the first 10 seconds of both runs.

## Graphs (Grafana, both runs, times in IST)

- grafana-web-pods-before-after.jpg
- grafana-web-cpu-before-after.jpg
