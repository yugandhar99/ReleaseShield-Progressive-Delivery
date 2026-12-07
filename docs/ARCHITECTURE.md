# ReleaseShield — Verified local architecture

This document describes **implemented, locally verified** work after Phases 1–6. It does not claim an AWS/EKS deployment or production-grade disaster recovery.

## Delivery architecture

```mermaid
flowchart TB
  PR[GitHub PR] --> Test[GitHub Actions: Python 3.12 / 3.14]
  Test --> Build[Docker build + Trivy security gate + SBOM]
  Build --> Kind[Local Kubernetes / Kind]
  Kind --> Argo[Argo Rollouts]
  Argo --> Stable[Stable checkout pods]
  Argo --> Canary[Canary checkout pods]
  Stable --> Prom[Prometheus /metrics]
  Canary --> Prom
  Prom --> Dashboard[Grafana SLI / SLO dashboard]
  Prom --> Gate[Prometheus-based Argo AnalysisTemplate]
  Gate --> Good[Pass metric: canary can proceed]
  Gate --> Bad[Fail metric: Argo aborts canary]
```

**Deployment boundary:** The regular ReleaseShield canary was verified at manual 25%, 50% and 100% steps, with request IDs matching application logs on all four updated pods. The controlled failure experiment instead used an **isolated recovery namespace**.

## Components and real evidence

| Component | Implementation | Evidence |
|---|---|---|
| FastAPI checkout | Synthetic API, health endpoints, request IDs, Prometheus counters and histograms | [Test suite](../tests/) · [CI workflow](../.github/workflows/ci.yml) |
| GitHub Actions | 3.12/3.14 test matrix, Docker check, vulnerability policy, SBOM artifact | [Successful Phase 6 CI run](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/actions/runs/47733745131) |
| Local Kubernetes | Kind namespace, container probes, rollout manifests | [v1.1.1 canary manifest](../k8s/rollouts/canary-v1.1.1-correlation.yaml) |
| Observability | kube-prometheus-stack, 4/4 ReleaseShield targets UP, Grafana six-panel dashboard | [Real SLO screenshot evidence](PHASE5_SLO_EVIDENCE.md) |
| Request correlation | X-Request-ID matched to structured JSON log on all four updated pods | [Four-pod proof](../evidence/phase5/request-correlation/stage100-verified-20261207T015642Z/final-correlation-proof.json) |
| Failure detection | Canary-only Prometheus SLI with Argo AnalysisRun | [Failed analysis](../evidence/phase6/rollback-20261207T020703Z/analysisruns.json) |
| Recovery | Automatic canary abort; then manual stable-manifest reapplication and HTTP 200 recovery | [Restoration report](PHASE6_ROLLBACK.md) |

## Security, data and failure boundaries

- No real payment processing, login system, persistent orders or production users.
- Demo fault injection is gated to development/test and requires explicit opt-in.
- The fault scenario ran in `releaseshield-recovery-lab`, separate from the verified main rollout.
- Argo canary weights in this lab approximate replica counts rather than service-mesh traffic percentages.
- The demonstrated automatic action was **abort**, not autonomous reapplication of a healthy Git manifest.
- Availability 100% and latency compliance 97.5% are results of one short synthetic-traffic measurement window, not production SLAs.
- Four unrelated Kind control-plane Prometheus targets were DOWN; four ReleaseShield application scrape targets were UP.
- OpenTelemetry distributed trace correlation and AWS/EKS rollout remain future work.

For a visual overview, evidence links, and the animated workflow, see the [repository README](../README.md).
