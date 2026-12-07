# ReleaseShield roadmap

| Phase | Scope | Evidence required | Status |
|---|---|---|---|
| 1 — Foundation | FastAPI synthetic checkout, health, metrics, tests, Docker, GitHub Actions | Local pytest + CI runs + image build | Verified: local tests, Docker build, and GitHub Actions CI |
| 2 — Kubernetes | Kind cluster, deployment, service, probes, rollout visibility | Real kubectl outputs and endpoint smoke | Verified locally with Kind and automated HTTP smoke tests; not yet in CI |
| 3 — Supply chain | Trivy scan, SBOM, artifact attestation, policy gates | CI artifacts and scan reports | Verified: Trivy scanning, CycloneDX SBOM, CI security gate and artifacts |
| 4 — Canary | Argo Rollouts, traffic shifting, promotion | Recorded successful canary | Locally verified: manual 25%, 50%, 100% canary promotion; automated rollback pending |
| 5 — Observability | Prometheus/Grafana, SLO, trace correlation | Real dashboard screenshots | In progress: Prometheus/Grafana, checkout SLOs, and request/log correlation verified locally; distributed tracing pending |
| 6 — Recovery | Faulty v2, automated rollback, failure injection | Before/after SLO, event and rollback evidence | Verified locally: Prometheus analysis caused automatic canary abort; stable manifest restored and checkout verified |
| 7 — Optional cloud | Terraform AWS/EKS with cost guardrails | Real deployment evidence and teardown | Planned |

Phase 1 is not a production release. Do not mark any planned phase as complete without a reproducible demonstration.
