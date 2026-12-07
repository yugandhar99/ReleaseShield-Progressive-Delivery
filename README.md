<div align="center"> 
  <img src="docs/assets/releaseshield-banner.png" alt="ReleaseShield — Secure Progressive Delivery and Recovery Lab" width="100%" />

  <p><strong>Build safely. Measure everything. Stop bad releases before they spread.</strong></p>

  <a href="https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/actions/workflows/ci.yml"><img alt="GitHub Actions CI" src="https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/actions/workflows/ci.yml/badge.svg" /></a>
  <img alt="Python 3.12 + 3.14" src="https://img.shields.io/badge/Python-3.12%20%7C%203.14-3776AB?logo=python&logoColor=white" />
  <img alt="Kubernetes Kind" src="https://img.shields.io/badge/Kubernetes-Kind-326CE5?logo=kubernetes&logoColor=white" />
  <img alt="Argo Rollouts" src="https://img.shields.io/badge/Progressive%20Delivery-Argo%20Rollouts-EF7B4D" />
  <img alt="Prometheus" src="https://img.shields.io/badge/Observability-Prometheus%20%2B%20Grafana-E6522C?logo=prometheus&logoColor=white" />
  <img alt="MIT license" src="https://img.shields.io/badge/License-MIT-14B8A6" />

  <p><a href="https://readme-typing-svg.herokuapp.com"><img alt="Animated description of ReleaseShield capabilities" src="https://readme-typing-svg.herokuapp.com?font=Fira+Code&weight=600&size=19&duration=2800&pause=950&color=12B8AB&center=true&vCenter=true&width=800&height=48&lines=CI%2FCD+%E2%86%92+Security+Gates+%E2%86%92+Canary;Prometheus+%E2%86%92+SLOs+%E2%86%92+Argo+Analysis;Detect+Bad+Releases+%E2%86%92+Abort+Safely;Every+Major+Claim+Links+to+Real+Evidence" /></a></p>

  [**Proof of work**](#proof-of-work) · [**Architecture**](#architecture) · [**Dashboard**](#real-monitoring-screenshots) · [**Recovery test**](#automated-abort--recovery) · [**Reproduce it**](#run-it-yourself) · [**Achievements**](#github-achievements--genuine-progress)
</div>

---

## ReleaseShield in 30 seconds

**ReleaseShield** is a hands-on, evidence-first **DevOps / SRE progressive delivery lab**. A synthetic FastAPI checkout service runs in a local Kubernetes (Kind) cluster. GitHub Actions tests and scans it; Argo Rollouts controls canary releases; Prometheus and Grafana measure checkout reliability; and Argo Analysis detects unhealthy canaries.

The most important experiment is real: an intentionally faulty **test-only** canary produced HTTP 503s, Prometheus measured **0% checkout success** for that canary, and Argo **automatically aborted the rollout**. The stable desired manifest was then **manually reapplied**, four healthy replicas were verified, and a recovery checkout returned HTTP 200. **This is not a claim of fully autonomous rollback or production deployment.**

<div align="center">
  <img src="docs/assets/releaseshield-delivery-loop.gif" alt="Animated verified ReleaseShield delivery stages, from CI and security scanning through canary, monitoring, analysis and recovery" width="100%" />
  <sub>Self-hosted animated release journey — every major stage has source files and recorded evidence below.</sub>
</div>

## At a glance — observed results

| CI / quality | Runtime / observability | Recovery |
| :--- | :--- | :--- |
| **28** Python tests passing locally | **4 / 4** canary replicas healthy | **0%** faulty-canary checkout success measured by Prometheus |
| **4 / 4** GitHub Actions checks passed on the Phase 6 PR | **100%** checkout availability in the five-minute SLO demo | **AnalysisRun: Failed** and **automatic abort: true** |
| Trivy vulnerability gate + CycloneDX SBOM | **97.5%** checkouts within **250 ms** in the SLO demo | Healthy baseline restored; **HTTP 200** recovery checkout |

> **Evidence scope:** These are timestamped local experiments using synthetic traffic, not continuously achieved production SLAs. The 100% and 97.5% figures come from a specific five-minute Prometheus query window on December 7, 2026.

## Proof of work

No fabricated screenshots or claimed cloud deployment: these links open the committed measurements, manifests, CI runs, and incident/recovery records.

| What was proven | Real proof | Result |
| :--- | :--- | :--- |
| Automated tests + build + security | [Phase 6 PR #16](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/pull/16) · [passing workflow](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/actions/runs/47733745131) | **4/4 CI jobs** |
| Docker + Kind deployment | [Kubernetes deployment evidence](docs/ROADMAP.md) · [canary manifest](k8s/rollouts/canary-v1.1.1-correlation.yaml) | Four healthy replicas |
| Progressive delivery | [Argo Rollouts runbook](docs/ARGO_ROLLOUTS.md) · [25/50/100% proof](docs/REQUEST_CORRELATION.md) | Manual checkpoints verified locally |
| Supply-chain checks | [Trivy policy in CI](.github/workflows/ci.yml) · [security/SBOM job](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/actions/runs/47733745131) | Security check passed; SBOM uploaded as workflow artifact |
| Checkout availability and latency SLOs | [Raw SLO values](evidence/phase5/slo/20261207T012800Z-checkout-slo.json) · [method](docs/CHECKOUT_SLOS.md) | **100% availability**, **97.5% under 250ms** |
| Real Grafana and Prometheus capture | [Screenshot report](docs/PHASE5_SLO_EVIDENCE.md) · [SHA-256 metadata](evidence/phase5/slo/20261207T012801Z/screenshots/capture-metadata.json) | Six-panel dashboard; 4/4 app targets UP |
| HTTP ↔ log correlation | [Four-pod proof](evidence/phase5/request-correlation/stage100-verified-20261207T015642Z/final-correlation-proof.json) · [runbook](docs/REQUEST_CORRELATION.md) | Exact request ID matched on **all 4 pods** |
| **Prometheus-driven canary abort** | [AnalysisRun JSON](evidence/phase6/rollback-20261207T020703Z/analysisruns.json) · [aborted rollout JSON](evidence/phase6/rollback-20261207T020703Z/rollout-after-analysis.json) | **0% measured → automatic abort** |
| Restoration after abort | [Healthy restored rollout](evidence/phase6/rollback-20261207T020703Z/restored-rollout.json) · [HTTP 200 response](evidence/phase6/rollback-20261207T020703Z/recovery-checkout.json) | Four healthy stable pods; successful checkout |

### Merged engineering milestones

[PR #11 — Security + SBOM](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/pull/11) · [PR #12 — Canary rollout](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/pull/12) · [PR #13 — Prometheus / Grafana](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/pull/13) · [PR #14 — Checkout SLOs](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/pull/14) · [PR #15 — Request correlation](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/pull/15) · [PR #16 — Automated canary abort](https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery/pull/16)

## Architecture

~~~mermaid
flowchart TB
    Dev[Developer / Pull Request] --> CI[GitHub Actions: tests on Python 3.12 + 3.14]
    CI --> Scan[Docker build + Trivy policy + CycloneDX SBOM]
    Scan --> Cluster[Local Kind Kubernetes cluster]
    Cluster --> Argo[Argo Rollouts]
    Argo --> Stable[Stable checkout replicas]
    Argo --> Canary[Canary checkout replicas]
    Stable --> Metrics[Prometheus /metrics]
    Canary --> Metrics
    Metrics --> Grafana[Grafana SLO dashboard]
    Metrics --> Analysis[Prometheus-backed Argo AnalysisTemplate]
    Analysis -->|Passing metric| Promote[Continue release]
    Analysis -->|Failing metric| Abort[Automatic canary abort]
    Abort --> Restore[Stable manifest reapplied after verification]
~~~

**Important:** The failure/abort experiment ran in the separate `releaseshield-recovery-lab` namespace, not against the main healthy checkout workload. Canary percentages in the local lab were approximated by replica counts; there is no production traffic router.

## Real monitoring screenshots

These are **actual screenshots captured with Playwright**, stored in this repo with checksum metadata, not generated dashboard illustrations.

<div align="center">
  <a href="evidence/phase5/slo/20261207T012801Z/screenshots/grafana-dashboard.png">
    <img src="evidence/phase5/slo/20261207T012801Z/screenshots/grafana-dashboard.png" alt="Real six-panel ReleaseShield Grafana dashboard showing 100 percent availability and 97.5 percent latency compliance" width="92%" />
  </a>
  <br />
  <sub>Six panels: throughput, HTTP 5xx errors, P95 latency, request count, checkout availability SLI, and requests within 250 ms.</sub>
</div>

<details>
<summary><strong>Expand the genuine Prometheus target-health screenshot</strong></summary>

![Prometheus scrape targets — four ReleaseShield application targets UP](evidence/phase5/slo/20261207T012801Z/screenshots/prometheus-targets.png)

The four ReleaseShield application targets were UP. Four unrelated Kind control-plane targets were DOWN and are documented rather than hidden. See [screenshot evidence](docs/PHASE5_SLO_EVIDENCE.md).
</details>

## Automated abort + recovery

~~~mermaid
sequenceDiagram
    participant Load as Synthetic checkout load
    participant Canary as Faulty test canary
    participant Prom as Prometheus
    participant Argo as Argo AnalysisRun
    participant Stable as Stable v1.1.1
    Load->>Canary: POST /api/v1/checkout
    Canary-->>Load: HTTP 503
    Prom->>Canary: Scrape /metrics
    Prom-->>Argo: Canary success rate = 0%
    Argo->>Argo: Fail success-rate gate
    Argo-->>Canary: Automatic rollout abort
    Note over Argo,Stable: Stable desired manifest manually reapplied
    Load->>Stable: Recovery checkout
    Stable-->>Load: HTTP 200
~~~

**Inspect the proof:** [AnalysisRun measurements](evidence/phase6/rollback-20261207T020703Z/analysisruns.json) · [Argo abort state](evidence/phase6/rollback-20261207T020703Z/rollout-after-analysis.json) · [restored 4/4 rollout](evidence/phase6/rollback-20261207T020703Z/restored-rollout.json) · [HTTP 200 checkout](evidence/phase6/rollback-20261207T020703Z/recovery-checkout.json) · [full experiment report](docs/PHASE6_ROLLBACK.md)

## Tech stack

| Area | Verified tools / patterns |
| :--- | :--- |
| API | Python, FastAPI, Pydantic, OpenAPI, structured JSON logs, request IDs |
| Delivery | GitHub Actions, Docker, Kubernetes (Kind), Argo Rollouts, manual canary checkpoints |
| Security | Non-root containers, Trivy vulnerability policy, CycloneDX SBOM |
| Observability | Prometheus, kube-prometheus-stack, ServiceMonitor, Grafana, checkout counters + histograms |
| Reliability | Availability and latency SLIs, canary-only analysis, failure injection, automatic abort |
| Evidence | Python tests, live HTTP calls, Kubernetes JSON, real browser screenshots, SHA-256 capture metadata |

## Run it yourself

~~~bash
git clone https://github.com/yugandhar99/ReleaseShield-Progressive-Delivery.git
cd ReleaseShield-Progressive-Delivery
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-dev.txt
python -m pytest -q
python scripts/http_smoke.py
~~~

Explore the [architecture](docs/ARCHITECTURE.md), [roadmap](docs/ROADMAP.md), [canary runbook](docs/ARGO_ROLLOUTS.md), [checkout SLOs](docs/CHECKOUT_SLOS.md), [correlation proof](docs/REQUEST_CORRELATION.md), and [recovery experiment](docs/PHASE6_ROLLBACK.md).

**Local cluster requirements:** Docker, Kind, kubectl, Helm, the Argo Rollouts controller/plugin and the monitoring stack. Applying the Kubernetes manifests requires a running Kind environment; a `git clone` alone does not provision the cluster. **Fault injection is opt-in, restricted to development/test, and must not run against real users.**

## GitHub achievements — genuine progress

This project has multiple genuinely merged PRs. That work can support **Pull Shark**, but GitHub alone awards achievements and controls tiers/eligibility. A beautiful README or repeated self-merges **cannot guarantee badges**.

| Achievement | Legitimate next action |
| :--- | :--- |
| **Pull Shark** | Continue making useful, reviewed PRs with real tests and merged improvements; check your GitHub profile for the actual badge. |
| **Pair Extraordinaire** | Work with a real contributor on a co-authored change in a merged PR. Never add fabricated co-authorship. |
| **Galaxy Brain** | Answer real questions in qualifying GitHub Discussions, where other people can accept helpful answers. |
| **Starstruck** | Publish reproducible value, share the project with genuine developers, and earn authentic stars over time. |
| **Quickdraw** | If a real issue is genuinely resolved quickly, close it; do not manufacture issues for badges. |

See the [project's achievement guide](docs/ACHIEVEMENTS.md). There are no guaranteed achievement unlocks, and no paid/exchanged stars or sham collaboration.

## Scope and known limitations

- **Local Kind**, not deployed to AWS/EKS; Terraform cloud deployment remains optional future work.
- **Synthetic checkout only:** no real payments, accounts, database or persistence.
- **Short-window SLO demonstration**, not a long-term production reliability guarantee.
- **Canary abort automatic; stable desired-state reapplication manual.** Do not misrepresent this as unattended end-to-end disaster recovery.
- **Request ID / log correlation implemented; distributed tracing is not.**
- **No service-mesh / gateway traffic routing**; weights are replica-based approximations.
- Four Kind control-plane scrape targets were DOWN, though all four ReleaseShield application targets were UP.

## Connect

<div align="center">
  <a href="https://github.com/yugandhar99"><img alt="GitHub" src="https://img.shields.io/badge/GitHub-Follow-181717?logo=github&logoColor=white" /></a>
  <a href="https://www.linkedin.com/in/yugandhar-devops"><img alt="LinkedIn" src="https://img.shields.io/badge/LinkedIn-Connect-0A66C2?logo=linkedin&logoColor=white" /></a>
  <a href="https://yugandhar-portfolio-psi.vercel.app/"><img alt="Portfolio" src="https://img.shields.io/badge/Portfolio-Projects-161B22?logo=vercel&logoColor=white" /></a>

  <p><strong>Made to be inspected, reproduced, and improved — not just starred.</strong></p>
  <p>If the evidence or code helps you, feedback, real issues, and contributions are welcome. ⭐</p>
</div>

**License:** [MIT](LICENSE).
