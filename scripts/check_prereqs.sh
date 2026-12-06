#!/usr/bin/env bash
set -euo pipefail

echo "=== RELEASESHIELD — WSL UBUNTU PREREQUISITES ==="
if grep -qi microsoft /proc/version 2>/dev/null; then
  echo "OS: WSL detected"
else
  echo "OS: Not identified as WSL (can still work on Linux)"
fi

for binary in git gh python3; do
  if command -v "$binary" >/dev/null 2>&1; then
    echo "OK: $binary => $(command -v "$binary")"
  else
    echo "MISSING: $binary. Install it before continuing." >&2
    exit 1
  fi
done

python3 - <<'PYIN'
import sys
print('Python:', sys.version.split()[0])
if sys.version_info < (3,11):
    raise SystemExit('ERROR: Python 3.11 or newer required')
PYIN

if ! python3 -m venv --help >/dev/null 2>&1; then
  echo "MISSING: python3-venv. Ubuntu: sudo apt update && sudo apt install python3-venv" >&2
  exit 1
fi

if ! gh auth status; then
  echo "GitHub CLI needs a valid login. Try: gh auth login" >&2
  exit 1
fi
OWNER="$(gh api user --jq .login)"
echo "GitHub login: $OWNER"
if [ "$OWNER" != "yugandhar99" ]; then
  echo "STOP: Expected yugandhar99, got $OWNER. Refusing to publish to another account." >&2
  exit 1
fi

if command -v docker >/dev/null 2>&1; then
  docker --version
  if docker info >/dev/null 2>&1; then
    echo "Docker daemon: READY"
  else
    echo "Docker daemon: NOT RUNNING. Local Python + GitHub CI can still proceed."
  fi
else
  echo "Docker: NOT INSTALLED (optional locally; GitHub CI will build the image)."
fi
for binary in kind kubectl; do
  if command -v "$binary" >/dev/null 2>&1; then
    echo "Optional: $binary found"
  else
    echo "Optional: $binary missing (needed only for Kubernetes phase)."
  fi
done
echo "=== CORE PREREQUISITES OK ==="
