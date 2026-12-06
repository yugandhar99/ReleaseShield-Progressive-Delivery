#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

bash scripts/check_prereqs.sh

echo "=== INSTALL PYTHON DEPENDENCIES INTO PROJECT VENV ==="
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements-dev.txt
python -m pip check

echo "=== RUN REAL UNIT AND HTTP TESTS ==="
python -m pytest -q
python -m compileall -q app tests

echo "=== RUN REAL LOCAL HTTP SMOKE TEST ==="
python -m uvicorn app.main:app --host 127.0.0.1 --port 18080 > /tmp/releaseshield-phase1-uvicorn.log 2>&1 &
SERVER_PID=$!
cleanup() { kill "$SERVER_PID" 2>/dev/null || true; wait "$SERVER_PID" 2>/dev/null || true; }
trap cleanup EXIT
SERVER_PID="$SERVER_PID" python3 - <<'PYIN'
import json, time, urllib.error, urllib.request
base = 'http://127.0.0.1:18080'
for attempt in range(40):
    try:
        with urllib.request.urlopen(base + '/health/ready', timeout=1) as resp:
            body = json.load(resp)
            assert resp.status == 200 and body['status'] == 'ready'
            break
    except (OSError, AssertionError):
        time.sleep(0.25)
else:
    raise SystemExit('HTTP smoke server did not become ready; inspect /tmp/releaseshield-phase1-uvicorn.log')
request = urllib.request.Request(base+'/api/v1/checkout',
    data=json.dumps({'cart_id': 'phase1_smoke', 'items': [{'sku': 'LAB_BOOK', 'quantity': 2, 'unit_price_cents': 1250}]}).encode(),
    headers={'Content-Type': 'application/json'},method='POST')
with urllib.request.urlopen(request, timeout=5) as resp:
    result=json.load(resp)
    assert resp.status==200 and result['total_cents']==2500
    assert result['status']=='simulated_success'
with urllib.request.urlopen(base+'/metrics',timeout=3) as resp:
    assert b'releaseshield_http_requests_total' in resp.read()
print('HTTP SMOKE: /health/ready OK; /api/v1/checkout OK; /metrics OK')
PYIN

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  echo "=== BUILD AND SMOKE TEST LOCAL DOCKER IMAGE ==="
  docker build -t releaseshield:phase1 .
  docker run --rm releaseshield:phase1 python -c "from app.main import app; assert app.title.startswith('ReleaseShield'); print('Container import OK')"
else
  echo "Docker build: skipped locally; GitHub Actions will build and verify the image."
fi

echo "=== PHASE 1 LOCAL VERIFICATION PASSED ==="
echo "Next: bash scripts/publish_wsl.sh"
