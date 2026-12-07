#!/usr/bin/env bash
set -euo pipefail

CTX="kind-releaseshield-lab"
NS="releaseshield-recovery-lab"
REPO="yugandhar99/ReleaseShield-Progressive-Delivery"

test "$(git branch --show-current)" = "feat/automated-canary-rollback"

OUT="evidence/phase6/rollback-20261207T020703Z"
test -f "$OUT/analysisruns.json"

echo "=== 1. VERIFY REAL AUTOMATED ABORT ==="

python3 - "$OUT" <<'PY'
import json
import math
import sys
from pathlib import Path

out = Path(sys.argv[1])

before = json.loads(
    (out / "before-rollout.json").read_text()
)
after = json.loads(
    (out / "rollout-after-analysis.json").read_text()
)
runs = json.loads(
    (out / "analysisruns.json").read_text()
)["items"]

assert before["status"]["phase"] == "Healthy"
assert after["status"]["abort"] is True
assert after["status"]["phase"] == "Degraded"
assert runs

run = max(
    runs,
    key=lambda r: r["metadata"]["creationTimestamp"]
)

assert run["status"]["phase"] == "Failed"

values = []
for metric in run["status"].get("metricResults", []):
    for measurement in metric.get("measurements", []):
        try:
            value = json.loads(measurement["value"])
            if isinstance(value, list) and len(value) == 1:
                number = float(value[0])
                if math.isfinite(number):
                    values.append(number)
        except (ValueError, TypeError, KeyError):
            pass

assert any(v < 0.99 for v in values)

print("PASS: Baseline was healthy")
print("PASS: Prometheus analysis failed")
print("PASS: Automatic abort recorded")
print("Measured values:", values)
PY

echo "=== 2. PRESERVE FINAL TRAFFIC LOG ==="

TRAFFIC_POD=$(
  kubectl --context "$CTX" -n "$NS" get pods -o json |
  python3 -c '
import json,sys
pods=json.load(sys.stdin)["items"]
matches=[
    p for p in pods
    if p["metadata"]["name"].startswith("phase6-traffic-")
]
matches.sort(key=lambda p:p["metadata"]["creationTimestamp"])
print(matches[-1]["metadata"]["name"] if matches else "")
'
)

if [ -n "$TRAFFIC_POD" ]; then
  kubectl --context "$CTX" -n "$NS" \
    logs "$TRAFFIC_POD" --timestamps \
    > "$OUT/traffic-final.txt"
  echo "PASS: Traffic logs preserved"
fi

echo "=== 3. RESTORE HEALTHY DESIRED STATE ==="

kubectl --context "$CTX" apply \
  -f k8s/recovery-lab/baseline.yaml

echo "=== 4. VERIFY RESTORED ROLLOUT ==="

PASS=0

for i in $(seq 1 60); do
  if kubectl --context "$CTX" -n "$NS" \
    get rollout releaseshield-recovery -o json |
    python3 -c '
import json,sys
r=json.load(sys.stdin)
s=r["status"]
assert s.get("phase")=="Healthy"
assert s.get("updatedReplicas")==4
assert s.get("availableReplicas")==4
assert not s.get("abort")
assert r["spec"]["template"]["spec"]["containers"][0]["image"]=="releaseshield:correlation-v1"
' 2>/dev/null; then
    PASS=1
    break
  fi
  sleep 2
done

test "$PASS" = 1
echo "PASS: Healthy baseline restored"

echo "=== 5. VERIFY ALL FOUR STABLE PODS ==="

kubectl --context "$CTX" -n "$NS" \
  get pods -l app=releaseshield-recovery -o json \
  > "$OUT/restored-pods.json"

POD=$(
python3 - "$OUT/restored-pods.json" <<'PY'
import json,sys

pods=json.load(open(sys.argv[1]))["items"]
active=[
    p for p in pods
    if not p["metadata"].get("deletionTimestamp")
]

assert len(active)==4

for p in active:
    c=p["spec"]["containers"][0]
    assert c["image"]=="releaseshield:correlation-v1"
    assert not any(
        e["name"]=="RELEASESHIELD_DEMO_FAULT"
        and e.get("value")=="error"
        for e in c.get("env",[])
    )
    assert any(
        s.get("name")=="api" and s.get("ready")
        for s in p["status"].get("containerStatuses",[])
    )

print(active[0]["metadata"]["name"])
PY
)

echo "PASS: Four healthy stable pods"

echo "=== 6. VERIFY SUCCESSFUL CHECKOUT AFTER RECOVERY ==="

kubectl --context "$CTX" -n "$NS" \
  exec "$POD" -- python -c '
import json,uuid,urllib.request

payload={
    "cart_id":"recovery_"+uuid.uuid4().hex[:12],
    "items":[{
        "sku":"BOOK_01",
        "quantity":1,
        "unit_price_cents":1299
    }]
}

request=urllib.request.Request(
    "http://127.0.0.1:8000/api/v1/checkout",
    data=json.dumps(payload).encode(),
    headers={"Content-Type":"application/json"},
    method="POST"
)

with urllib.request.urlopen(request,timeout=10) as r:
    body=json.load(r)
    assert r.status==200
    assert body["release"]=="1.1.1"
    assert body["status"]=="simulated_success"
    print(json.dumps({
        "status":"PASS",
        "http_status":200,
        "release":body["release"],
        "request_id":r.headers["X-Request-ID"]
    }))
' | tee "$OUT/recovery-checkout.json"

echo "=== 7. CAPTURE RESTORED ROLLOUT ==="

kubectl --context "$CTX" -n "$NS" \
  get rollout releaseshield-recovery -o json \
  > "$OUT/restored-rollout.json"

echo "=== 8. VERIFY ORIGINAL RELEASESHIELD ==="

kubectl --context "$CTX" -n releaseshield \
  get rollout releaseshield-canary -o json |
python3 -c '
import json,sys
r=json.load(sys.stdin)
s=r["status"]
assert s.get("phase")=="Healthy"
assert s.get("availableReplicas")==4
print("PASS: Original ReleaseShield still healthy")
'

echo "=== 9. GENERATE EVIDENCE REPORT ==="

python3 - "$OUT" <<'PY'
import json,sys
from pathlib import Path

out=Path(sys.argv[1])
runs=json.loads((out/"analysisruns.json").read_text())["items"]
run=max(runs,key=lambda x:x["metadata"]["creationTimestamp"])

after=json.loads(
    (out/"rollout-after-analysis.json").read_text()
)
restored=json.loads(
    (out/"restored-rollout.json").read_text()
)
checkout=json.loads(
    (out/"recovery-checkout.json").read_text()
)

assert after["status"]["abort"] is True
assert restored["status"]["phase"]=="Healthy"
assert checkout["status"]=="PASS"

report=f"""# Phase 6 — Automated Canary Failure Detection and Recovery

## Environment

Local Kind cluster, isolated namespace
`releaseshield-recovery-lab`.

The original ReleaseShield deployment was not modified.

## Experimental sequence

1. Started with four healthy v1.1.1 replicas
2. Deployed an intentionally faulty test canary
3. Generated synthetic checkout traffic
4. Prometheus detected a 0% canary checkout success rate
5. Argo AnalysisRun failed its metric gate
6. Argo automatically aborted the faulty rollout
7. Reapplied the stable desired configuration
8. Verified four healthy stable replicas
9. Verified a successful HTTP 200 checkout

## Verified results

- AnalysisRun: `{run["metadata"]["name"]}`
- Analysis phase: `{run["status"]["phase"]}`
- Automated abort flag: `{after["status"]["abort"]}`
- Aborted rollout phase: `{after["status"]["phase"]}`
- Restored rollout phase: `{restored["status"]["phase"]}`
- Stable available replicas: {restored["status"]["availableReplicas"]}/4
- Recovery checkout status: {checkout["http_status"]}
- Recovery release: {checkout["release"]}

## Evidence

All raw evidence is preserved in:

`{out.as_posix()}`

Important files:

- `before-rollout.json`
- `analysisruns.json`
- `rollout-after-analysis.json`
- `pods-after-analysis.json`
- `events.txt`
- `traffic.txt`
- `restored-rollout.json`
- `restored-pods.json`
- `recovery-checkout.json`

## Limitations

- Synthetic traffic and intentional faults only
- Tested in an isolated local Kind namespace
- No traffic-router integration; canary weighting is approximate
- Automatic failure detection and abort were verified
- Restoring the Git/Kubernetes desired manifest was a separate manual action
- Not a production disaster-recovery demonstration
"""

Path("docs/PHASE6_ROLLBACK.md").write_text(report)
print("PASS: Phase 6 report generated")

roadmap=Path("docs/ROADMAP.md")
lines=roadmap.read_text().splitlines()

found=False
for i,line in enumerate(lines):
    if line.startswith("| 6 — Recovery |"):
        assert line.endswith("| Planned |")
        lines[i]=line[:-len("Planned |")]+(
            "Verified locally: Prometheus analysis caused automatic "
            "canary abort; stable manifest restored and checkout verified |"
        )
        found=True
        break

assert found,"Phase 6 roadmap entry not found"
roadmap.write_text("\n".join(lines)+"\n")

print("PASS: Roadmap updated")
PY

echo "=== 10. FINAL VALIDATION ==="

source .venv/bin/activate
python -m pytest -q

git add \
  scripts/run_phase6_experiment.sh \
  scripts/finalize_phase6.sh \
  k8s/recovery-lab/ \
  docs/PHASE6_ROLLBACK.md \
  docs/ROADMAP.md \
  evidence/phase6/

git diff --cached --check

echo "=== 11. COMMIT AND PUSH ==="

git commit -m "feat: demonstrate Prometheus-driven automatic canary abort"

git push -u origin feat/automated-canary-rollback

echo "=== 12. CREATE PHASE 6 PR ==="

gh pr create \
  --repo "$REPO" \
  --base main \
  --head feat/automated-canary-rollback \
  --title "feat: add automated canary failure detection and recovery lab" \
  --body "## Summary
- Add an isolated Argo Rollouts recovery lab
- Monitor canary-only checkout success with Prometheus
- Detect intentional HTTP 503 failures
- Automatically abort the unhealthy canary
- Restore healthy stable configuration
- Preserve real AnalysisRun, rollout, traffic and recovery evidence

## Verification
- Prometheus measurement: 0% canary success
- AnalysisRun: Failed as expected
- Automatic abort: confirmed
- Stable configuration restored: Healthy, 4/4
- Recovery checkout: HTTP 200
- Original ReleaseShield workload unaffected

## Limitations
- Local Kind demonstration only
- Reapplying the desired stable manifest is a separate recovery action
- Replica-based approximate canary weights"

echo "=== PHASE 6 PR CREATED ==="

gh pr view feat/automated-canary-rollback \
  --repo "$REPO" \
  --json number,state,url

git status --short --branch
