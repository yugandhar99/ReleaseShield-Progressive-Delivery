#!/usr/bin/env bash
set -euo pipefail

CTX=kind-releaseshield-lab
OUT="evidence/phase5/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$OUT"

echo "=== CAPTURE KUBERNETES EVIDENCE ==="

{
  echo "Captured UTC: $(date -u)"
  echo "Git commit: $(git rev-parse HEAD)"

  echo "=== HELM RELEASE ==="
  helm list -n monitoring --kube-context "$CTX"

  echo "=== MONITORING PODS ==="
  kubectl --context "$CTX" -n monitoring get pods

  echo "=== PROMETHEUS STATUS ==="
  kubectl --context "$CTX" -n monitoring get prometheus

  echo "=== SERVICEMONITOR ==="
  kubectl --context "$CTX" -n monitoring get servicemonitor releaseshield-canary

  echo "=== METRICS SERVICE ==="
  kubectl --context "$CTX" -n releaseshield get svc releaseshield-canary-metrics

  echo "=== METRICS ENDPOINTS ==="
  kubectl --context "$CTX" -n releaseshield get endpointslice \
    -l kubernetes.io/service-name=releaseshield-canary-metrics

  echo "=== CANARY HEALTH ==="
  kubectl --context "$CTX" -n releaseshield get rollout releaseshield-canary
} | tee "$OUT/kubernetes-proof.txt"

echo "=== CONNECT TO PROMETHEUS ==="

kubectl --context "$CTX" -n monitoring \
  port-forward svc/monitoring-kube-prometheus-prometheus :9090 \
  > "$OUT/port-forward.log" 2>&1 &

PF_PID=$!
trap 'kill "$PF_PID" 2>/dev/null || true' EXIT

PORT=""
for i in $(seq 1 20); do
  PORT=$(sed -nE \
    's/^Forwarding from 127\.0\.0\.1:([0-9]+) -> 9090$/\1/p' \
    "$OUT/port-forward.log" | head -1)
  if [[ -n "$PORT" ]]; then break; fi
  sleep 1
done

if [[ -z "$PORT" ]]; then
  echo "ERROR: Prometheus port-forward failed"
  cat "$OUT/port-forward.log"
  exit 1
fi

python3 - "$PORT" "$OUT" <<'PY'
import json
import sys
import time
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

port, directory = sys.argv[1:]
base = f"http://127.0.0.1:{port}"
out = Path(directory)

def fetch(path):
    with urlopen(base + path, timeout=10) as response:
        data = json.load(response)
    if data["status"] != "success":
        raise RuntimeError(data)
    return data["data"]

def query(expression):
    data = fetch("/api/v1/query?" + urlencode({"query": expression}))
    values = data["result"]
    return float(values[0]["value"][1]) if values else None

selected = []
for attempt in range(30):
    data = fetch("/api/v1/targets?state=active")
    selected = [
        t for t in data["activeTargets"]
        if t.get("labels", {}).get("namespace") == "releaseshield"
        and (
            t.get("labels", {}).get("service") == "releaseshield-canary-metrics"
            or "releaseshield-canary" in t.get("scrapePool", "")
        )
    ]
    if len(selected) == 4 and all(t["health"] == "up" for t in selected):
        break
    time.sleep(2)

report = {
    "captured_at_utc": datetime.now(timezone.utc).isoformat(),
    "expected_targets": 4,
    "discovered_targets": len(selected),
    "targets": [
        {
            "pod": t.get("labels", {}).get("pod", ""),
            "health": t["health"],
            "last_scrape": t.get("lastScrape", ""),
            "last_error": t.get("lastError", "")
        }
        for t in selected
    ],
    "request_count": query(
        'sum(releaseshield_http_requests_total{namespace="releaseshield"})'
    ),
    "latency_observations": query(
        'sum(releaseshield_http_request_duration_seconds_count{namespace="releaseshield"})'
    )
}

(out / "prometheus-proof.json").write_text(
    json.dumps(report, indent=2) + "\n"
)

print(json.dumps(report, indent=2))

if len(selected) != 4 or any(t["health"] != "up" for t in selected):
    raise SystemExit("FAIL: Expected four UP Prometheus targets")

if not report["request_count"] or not report["latency_observations"]:
    raise SystemExit("FAIL: No application request/latency samples found")

print("PASS: Prometheus evidence verified")
PY

echo "=== EVIDENCE FILES ==="
find "$OUT" -maxdepth 1 -type f -print

echo "=== EVIDENCE CAPTURE COMPLETE ==="
