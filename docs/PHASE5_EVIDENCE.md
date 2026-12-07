# Phase 5 — Observability Evidence

## Environment
- Kubernetes: local Kind cluster
- Helm chart: kube-prometheus-stack 94.5.0
- Prometheus and Grafana
- ReleaseShield Argo Rollouts canary v1.1.0

## Verified results
- Four ReleaseShield Prometheus scrape targets UP
- No reported errors scraping the four application targets
- Grafana dashboard loaded with four panels
- 102 synthetic checkout requests visible
- HTTP 5xx error rate: 0% during observed checkout traffic
- P95 checkout latency: approximately 4.7 ms during active traffic
- Original canary workload remained healthy

## Actual screenshots

![ReleaseShield Grafana dashboard](../evidence/phase5/20261207T004358Z/screenshots/grafana-dashboard.png)

![Prometheus target health](../evidence/phase5/20261207T004358Z/screenshots/prometheus-targets.png)

## Machine-readable evidence

- evidence/phase5/20261207T004358Z/kubernetes-proof.txt
- evidence/phase5/20261207T004358Z/prometheus-proof.json
- evidence/phase5/20261207T004358Z/screenshots/capture-metadata.json

The screenshot metadata contains SHA-256 checksums.

## Known limitations

Four Kubernetes control-plane monitoring targets were DOWN
in the local Kind environment:
- kube-controller-manager
- kube-etcd
- kube-proxy
- kube-scheduler

These target errors are retained in the original screenshot.
The ReleaseShield application targets were all UP.

The 102 checkouts are synthetic, not real payments.
The observed metrics are not a production reliability guarantee.

Formal SLO objectives, trace correlation, and
automated canary rollback remain pending.
