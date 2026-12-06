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

echo "=== RUN REAL LOCAL HTTP SMOKE TEST (DYNAMIC PORT) ==="
python scripts/http_smoke.py

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  echo "=== BUILD AND SMOKE TEST LOCAL DOCKER IMAGE ==="
  docker build -t releaseshield:phase1 .
  docker run --rm releaseshield:phase1 python -c "from app.main import app; assert app.title.startswith('ReleaseShield'); print('Container import OK')"
else
  echo "Docker build: skipped locally; GitHub Actions will build and verify the image."
fi

echo "=== PHASE 1 LOCAL VERIFICATION PASSED ==="
echo "Next: bash scripts/publish_wsl.sh"
