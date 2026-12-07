# ReleaseShield Checkout SLOs

## Scope

Synthetic POST /api/v1/checkout requests.

This is a local reliability lab, not a production SLA.

## Availability SLO

Target: At least 99% of checkout requests succeed.

SLI:
  HTTP 2xx checkout responses / all checkout responses

A failed HTTP 5xx request reduces availability.
For this lab, HTTP 4xx responses also count as unsuccessful.

## Latency SLO

Target: At least 95% of checkout requests complete
within 250 milliseconds.

SLI:
  Checkout requests <= 250 ms / all checkout requests

Use the existing Prometheus histogram bucket le="0.25".

## Evaluation

- Demonstration query window: 5 minutes
- Insufficient or zero traffic: inconclusive, not a pass
- Synthetic traffic only
- Prometheus retention: 12 hours
- No claim of 30-day SLO compliance

## Error budgets

Availability: 1% unsuccessful requests.
Latency: 5% requests exceeding 250 ms.

## Next validation

- Generate synthetic checkout traffic
- Query real Prometheus counters
- Capture SLI values and timestamped evidence
- Add Grafana SLO panels
- Test degraded metrics in an isolated environment
- Establish request or trace correlation
