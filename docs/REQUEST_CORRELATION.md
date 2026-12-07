# Request ID Correlation — Local Verification

## Problem

The original application returned an HTTP request ID,
but the corresponding structured INFO log was not
visible in Kubernetes pod logs.

## Fix

Configure the ReleaseShield application logger to emit
INFO-level JSON events to standard output.

## Verified Docker test

- Checkout result: simulated_success
- Application release: 1.0.0
- Request ID: `94b0a70fc3b8421ca7955c918ad64a37`
- Exact matching log entry: verified
- HTTP response status: 200

## Evidence

- `evidence/phase5/request-correlation/local-20261207T014257Z/response-proof.json`
- `evidence/phase5/request-correlation/local-20261207T014257Z/log-proof.txt`
- `evidence/phase5/request-correlation/local-20261207T014257Z/container-logs.txt`

## Remaining work

- Run automated regression tests
- Deploy the corrected image into local Kind
- Verify the same request ID in Kubernetes pod logs
- Record canary promotion evidence

This is request/log correlation, not distributed tracing.
