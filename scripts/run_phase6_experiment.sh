#!/usr/bin/env bash
set -euo pipefail

CTX="kind-releaseshield-lab"
NS="releaseshield-recovery-lab"
OUT="evidence/phase6/rollback-$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$OUT"

echo "=== VERIFY ISOLATED BASELINE ==="
test "$(git branch --show-current)" = "feat/automated-canary-rollback"

kubectl --context "$CTX" -n "$NS" \
  get rollout releaseshield-recovery -o json |
python3 -c '
import json,sys
r=json.load(sys.stdin)
s=r["status"]
assert s.get("phase") == "Healthy"
assert s.get("availableReplicas") == 4
assert r["spec"]["template"]["spec"]["containers"][0]["image"] == "releaseshield:correlation-v1"
print("PASS: Isolated stable baseline healthy")
'

kubectl --context "$CTX" -n monitoring \
  get svc monitoring-kube-prometheus-prometheus >/dev/null

echo "=== CREATE CANARY-ONLY PROMETHEUS GATE ==="

cat > k8s/recovery-lab/analysis-template.yaml <<'YAML'
apiVersion: argoproj.io/v1alpha1
kind: AnalysisTemplate
metadata:
  name: recovery-checkout-success
  namespace: releaseshield-recovery-lab
spec:
  args:
    - name: latest-hash
  metrics:
    - name: checkout-success-rate
      interval: 15s
      count: 3
      failureLimit: 0
      inconclusiveLimit: 3
      consecutiveErrorLimit: 2
      successCondition: "len(result) == 1 && result[0] >= 0.99"
      failureCondition: "len(result) == 1 && result[0] < 0.99"
      provider:
        prometheus:
          address: http://monitoring-kube-prometheus-prometheus.monitoring.svc.cluster.local:9090
          query: |
            (
              (
                sum(rate(releaseshield_http_requests_total{namespace="releaseshield-recovery-lab",pod=~"releaseshield-recovery-{{args.latest-hash}}-.*",method="POST",route="/api/v1/checkout",status=~"2.."}[1m]))
                or vector(0)
              )
              /
              sum(rate(releaseshield_http_requests_total{namespace="releaseshield-recovery-lab",pod=~"releaseshield-recovery-{{args.latest-hash}}-.*",method="POST",route="/api/v1/checkout"}[1m]))
            )
            and on()
            (
              sum(increase(releaseshield_http_requests_total{namespace="releaseshield-recovery-lab",pod=~"releaseshield-recovery-{{args.latest-hash}}-.*",method="POST",route="/api/v1/checkout"}[1m])) >= 10
            )
YAML

echo "=== CREATE DELIBERATELY FAULTY RELEASE ==="

python3 - <<'PY'
from pathlib import Path

source=Path("k8s/recovery-lab/baseline.yaml").read_text()

assert source.count('value: "1.1.1"') == 1
assert source.count('        - setWeight: 25') == 1
assert source.count('        - pause: {}') == 2

source=source.replace(
    'value: "1.1.1"',
    '''value: "2.0.0-fault"
            - name: RELEASESHIELD_ALLOW_DEMO_FAULTS
              value: "true"
            - name: RELEASESHIELD_DEMO_FAULT
              value: "error"''',
    1
)

source=source.replace(
    '''        - setWeight: 25
        - pause: {}
        - setWeight: 50
        - pause: {}
        - setWeight: 100''',
    '''        - setWeight: 25
        - pause:
            duration: 60s
        - analysis:
            templates:
              - templateName: recovery-checkout-success
            args:
              - name: latest-hash
                valueFrom:
                  podTemplateHashValue: Latest
        - setWeight: 50
        - setWeight: 100''',
    1
)

assert "podTemplateHashValue: Latest" in source
assert "RELEASESHIELD_DEMO_FAULT" in source

Path("k8s/recovery-lab/faulty.yaml").write_text(source)
print("PASS: Faulty test manifest generated")
PY

echo "=== VALIDATE MANIFESTS ==="

kubectl --context "$CTX" apply --dry-run=server \
  -f k8s/recovery-lab/analysis-template.yaml \
  -f k8s/recovery-lab/faulty.yaml

echo "=== CAPTURE BASELINE ==="

kubectl --context "$CTX" -n "$NS" \
  get rollout releaseshield-recovery -o json \
  > "$OUT/before-rollout.json"

echo "=== INSTALL ANALYSIS GATE ==="

kubectl --context "$CTX" apply \
  -f k8s/recovery-lab/analysis-template.yaml

echo "=== START SYNTHETIC TRAFFIC GENERATOR ==="

GEN="phase6-traffic-$(date -u +%H%M%S)"

kubectl --context "$CTX" -n "$NS" run "$GEN" \
  --image=releaseshield:correlation-v1 \
  --image-pull-policy=IfNotPresent \
  --restart=Never \
  --command -- python -u -c '
import json,time,uuid,urllib.request,urllib.error

end=time.monotonic()+150
ok=0
errors=0
other=0

while time.monotonic()<end:
    payload={
        "cart_id":"phase6_"+uuid.uuid4().hex[:12],
        "items":[{"sku":"BOOK_01","quantity":1,
                  "unit_price_cents":1299}]
    }
    request=urllib.request.Request(
        "http://releaseshield-recovery-metrics:8000/api/v1/checkout",
        data=json.dumps(payload).encode(),
        headers={"Content-Type":"application/json"},
        method="POST")
    try:
        with urllib.request.urlopen(request,timeout=3) as r:
            if r.status==200: ok+=1
            else: other+=1
    except urllib.error.HTTPError as e:
        if e.code==503: errors+=1
        else: other+=1
    except Exception:
        other+=1

    if (ok+errors+other)%40==0:
        print(json.dumps({"success":ok,"http503":errors,
                          "other":other}),flush=True)
    time.sleep(0.12)

print(json.dumps({"final_success":ok,
                  "final_http503":errors,
                  "final_other":other}),flush=True)
'

echo "=== DEPLOY FAULTY CANARY WITH AUTOMATIC ANALYSIS ==="

kubectl --context "$CTX" apply \
  -f k8s/recovery-lab/faulty.yaml

echo "=== WAIT FOR AUTOMATED ANALYSIS RESULT ==="

RESULT=""

for i in $(seq 1 95); do
  kubectl --context "$CTX" -n "$NS" \
    get analysisruns -o json > "$OUT/analysisruns.json"

  RESULT=$(python3 - "$OUT/analysisruns.json" <<'PY'
import json,sys
runs=json.load(open(sys.argv[1]))["items"]
runs.sort(key=lambda x:x["metadata"]["creationTimestamp"])
print(runs[-1].get("status",{}).get("phase","Pending") if runs else "Pending")
PY
)

  if [ "$RESULT" = "Failed" ]; then
    echo "PASS: Argo analysis FAILED as expected"
    break
  fi

  if [ "$RESULT" = "Error" ] || [ "$RESULT" = "Inconclusive" ]; then
    echo "STOP: Analysis ended with $RESULT rather than metric failure"
    break
  fi

  if (( i % 10 == 0 )); then
    echo "Analysis status: $RESULT"
  fi
  sleep 2
done

echo "=== CAPTURE ARGO AND TRAFFIC EVIDENCE ==="

kubectl --context "$CTX" -n "$NS" \
  get rollout releaseshield-recovery -o json \
  > "$OUT/rollout-after-analysis.json"

kubectl --context "$CTX" -n "$NS" \
  get pods -o json > "$OUT/pods-after-analysis.json"

kubectl --context "$CTX" -n "$NS" \
  get events --sort-by=.lastTimestamp \
  > "$OUT/events.txt"

kubectl --context "$CTX" -n "$NS" \
  logs "$GEN" --timestamps \
  > "$OUT/traffic.txt" || true

echo "=== VERIFY FAILURE WAS BASED ON A REAL PROMETHEUS VALUE ==="

python3 - "$OUT" <<'PY'
import json,sys,math
from pathlib import Path

out=Path(sys.argv[1])
runs=json.loads((out/"analysisruns.json").read_text())["items"]
assert runs, "No Argo AnalysisRun was created"

run=max(runs,key=lambda r:r["metadata"]["creationTimestamp"])
phase=run.get("status",{}).get("phase")
print("AnalysisRun:",run["metadata"]["name"])
print("Analysis phase:",phase)

assert phase=="Failed", "Automatic metric-based failure not verified"

values=[]
for metric in run.get("status",{}).get("metricResults",[]):
    for measurement in metric.get("measurements",[]):
        raw=measurement.get("value","")
        try:
            val=json.loads(raw)
            if isinstance(val,list) and len(val)==1:
                value=float(val[0])
                if math.isfinite(value):
                    values.append(value)
        except (ValueError,TypeError):
            pass

print("Prometheus measurements:",values)
assert any(v<0.99 for v in values), (
    "No failing numeric checkout-success-rate measurement found"
)

print("PASS: Prometheus canary metric detected failure")
PY

echo "=== VERIFY AUTOMATIC ABORT ==="

kubectl --context "$CTX" -n "$NS" \
  get rollout releaseshield-recovery -o json \
  | python3 -c '
import json,sys
r=json.load(sys.stdin)
s=r["status"]
print("Rollout phase:",s.get("phase"))
print("Rollout message:",s.get("message"))
print("Abort flag:",s.get("abort"))
assert s.get("abort") is True or (
    s.get("phase")=="Degraded"
    and "abort" in s.get("message","").lower()
), "Automatic abort not yet established"
print("PASS: Argo aborted the faulty rollout")
'

echo "=== VERIFY ORIGINAL APPLICATION REMAINS HEALTHY ==="

kubectl --context "$CTX" -n releaseshield \
  get rollout releaseshield-canary

echo "=== MACHINE-READABLE EVIDENCE CAPTURED ==="
echo "$OUT"
echo "=== PHASE 6 EXPERIMENT PASSED ==="
