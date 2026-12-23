# Losing the worker node that held both web pods, 2026-12-23

The spot instance behind the node was terminated through AWS at 16:54:21 UTC. It held both web pods, both loan-review
api pods, the only audit pod, one decision-engine pod and Prometheus.
Public checks: the home page twice a second and the status page once a second, from outside.

## Result

- 590 checks, 0 failed (home 393, status 197). The slowest took 1.1 s.
- 16:54:21 Karpenter got the message from AWS that the instance was terminated and started emptying the node.
- 16:54:24 new web and api pods had started on the other worker node.
- 16:54:26 and 16:54:29 two replacement nodes were launched. The first was usable at 16:55:02.
- 16:55:19 every service had all its pods again, about 58 seconds after the loss.

I expected the public site to go down. It did not, because the old pods got time to stop while the new ones started. The
20-second shutdown wait added earlier the same day probably helped; this was not tested without it.

## What was interrupted

- audit has one pod. It had none ready for about 55 seconds, and again for about 13 seconds when Karpenter removed the
  extra node at 16:56:53.
- Prometheus moved to another node, so its graphs have a gap.

## Not proven

- A sudden crash. Here AWS announced the termination and the machine shut down in order. A frozen or disconnected node
  gives no warning, and Kubernetes needs longer to notice.
- Pods can still share one node. After the test both applications-api pods and both status-api pods were on
  the same node, because the chart only prefers to spread them.
