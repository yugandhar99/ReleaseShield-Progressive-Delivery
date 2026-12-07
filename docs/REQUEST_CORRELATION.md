# Request Correlation — Verified Kubernetes Rollout

## Problem

The original service generated an `X-Request-ID`
header, but its matching structured INFO log was
not visible in Kubernetes pod logs.

## Fix

Configure the `releaseshield` application logger
to emit structured JSON INFO messages to stdout.

## Testing

- 28 Python tests passed locally
- Request-correlation regression test passed
- Docker request-to-log correlation verified
- Kubernetes request-to-log correlation verified

## Argo Rollouts — v1.1.1

- Image: `releaseshield:correlation-v1`
- 25% stage: verified
- 50% stage: verified
- 100% stage: completed and Healthy
- Final replicas: 4/4 updated and available
- Final correlation: 4/4 pods verified

## Evidence

- Docker: `evidence/phase5/request-correlation/local-20261207T014257Z`
- 25% stage: `evidence/phase5/request-correlation/kind-20261207T015134Z`
- 50% stage: `evidence/phase5/request-correlation/stage50-20261207T015346Z`
- Final 100% stage: `evidence/phase5/request-correlation/stage100-verified-20261207T015642Z`
- Python tests: `evidence/phase5/request-correlation/pytest-proof.txt`

The earlier `stage100-*` snapshot was captured
while the rollout was still progressing. The
`stage100-verified-*` evidence is the final proof.

## Verified final pods

- `releaseshield-canary-58d78b6948-2pfkb` — `d9d8cecd29e442c5a943bca8b41dd15e` — PASS
- `releaseshield-canary-58d78b6948-5wfmc` — `c7d01e2c9eaa45d7a7bec9fb472a4359` — PASS
- `releaseshield-canary-58d78b6948-hjzc9` — `60fee3f5520040afb7a134b8462fe806` — PASS
- `releaseshield-canary-58d78b6948-rjn57` — `39aaa1e22c3f46b9956852b8692c3fe5` — PASS

## Limitations

- Verified locally in Kind, not a production cluster
- Canary weights approximate replica distribution
- Request/log correlation is not distributed tracing
- Automated canary failure analysis and rollback
  remain pending
