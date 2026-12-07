#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

LOG_FILE=$(mktemp)
PF_PID=""

cleanup() {
  if [[ -n "$PF_PID" ]]; then
    kill "$PF_PID" 2>/dev/null || true
    wait "$PF_PID" 2>/dev/null || true
  fi
  rm -f "$LOG_FILE"
}

trap cleanup EXIT

echo "=== VERIFY KUBERNETES DEPLOYMENT ==="

kubectl --context kind-releaseshield-lab \
  -n releaseshield \
  rollout status deployment/releaseshield-api --timeout=120s

echo "=== START DYNAMIC PORT FORWARD ==="

kubectl --context kind-releaseshield-lab \
  -n releaseshield \
  port-forward --address 127.0.0.1 \
  svc/releaseshield-api :80 >"$LOG_FILE" 2>&1 &

PF_PID=$!
PORT=""

for ((i=0; i<60; i++)); do
  if ! kill -0 "$PF_PID" 2>/dev/null; then
    cat "$LOG_FILE"
    exit 1
  fi

  PORT=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> .*/\1/p' "$LOG_FILE" | head -n 1)

  if [[ -n "$PORT" ]]; then
    break
  fi

  sleep 0.25
done

if [[ -z "$PORT" ]]; then
  cat "$LOG_FILE"
  echo "ERROR: Port forwarding did not start"
  exit 1
fi

BASE="http://127.0.0.1:$PORT"
echo "Using $BASE"

echo "=== TEST LIVENESS ==="
curl --noproxy '*' -fsS "$BASE/health/live" |
  python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["status"]=="alive"; print("PASS: liveness")'

echo "=== TEST READINESS ==="
curl --noproxy '*' -fsS "$BASE/health/ready" |
  python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["status"]=="ready"; print("PASS: readiness")'

echo "=== TEST VERSION ==="
curl --noproxy '*' -fsS "$BASE/api/v1/version" |
  python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["service"]=="releaseshield"; print("PASS: version")'

echo "=== TEST CHECKOUT ==="
curl --noproxy '*' -fsS \
  -X POST "$BASE/api/v1/checkout" \
  -H "Content-Type: application/json" \
  -d '{"cart_id":"demo_123","items":[{"sku":"BOOK_01","quantity":2,"unit_price_cents":1299}]}' |
  python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["status"]=="simulated_success" and d["total_cents"]==2598; print("PASS: checkout")'

echo "=== TEST PROMETHEUS METRICS ==="
curl --noproxy '*' -fsS "$BASE/metrics" |
  python3 -c 'import sys; data=sys.stdin.read(); assert "releaseshield_http_requests_total" in data; print("PASS: metrics")'

echo "=== ALL KUBERNETES HTTP TESTS PASSED ==="
