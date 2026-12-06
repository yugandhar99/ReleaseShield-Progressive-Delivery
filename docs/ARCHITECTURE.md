# ReleaseShield — Phase 1 architecture

```mermaid
flowchart LR
    Client[Client or synthetic traffic] --> API[FastAPI checkout service]
    API --> Checkout[Deterministic demo response]
    API --> Metrics[Prometheus /metrics]
    API --> Probe[Live and ready probes]
    GitHub[GitHub Pull Request] --> CI[GitHub Actions: Python 3.12/3.14 tests]
    CI --> Docker[Non-root Docker build]
    Docker --> Kind[Optional Kind / Kubernetes deployment]
```

## Scope

- Real ASGI HTTP application, real local tests, real CI after GitHub publication.
- Deterministic **synthetic** checkout: no payment, database, user accounts, or persistent order storage.
- Prometheus request counters and duration histograms with bounded route labels.
- Demo fault injection is permitted only in `development` or `test` and requires explicit opt-in.
- No canary controller or automated rollback yet. Those are planned for later phases.
- Kubernetes manifests are starter deployment assets, not evidence of a tested cluster until Kind validation is run.

## Security boundaries

The application does not collect secrets or card data. The Docker image uses a non-root user. CI has read-only repository permissions. The example is a demonstration and **not production-hardened**; dependencies are version-ranged, not locked, and no database or authentication is configured.
