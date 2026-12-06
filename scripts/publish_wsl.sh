#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
REPO='ReleaseShield-Progressive-Delivery'
OWNER='yugandhar99'

echo "=== CHECK AUTH + ACCOUNT ==="
command -v gh >/dev/null
gh auth status
ACTUAL_OWNER="$(gh api user --jq .login)"
if [ "$ACTUAL_OWNER" != "$OWNER" ]; then
  echo "ERROR: GitHub account mismatch: $ACTUAL_OWNER != $OWNER" >&2; exit 1
fi

echo "=== VERIFY PROJECT BEFORE PUBLISHING ==="
if [ ! -x .venv/bin/python ]; then
  echo "Run bash scripts/setup_verify.sh first" >&2; exit 1
fi
.venv/bin/python -m pytest -q
.venv/bin/python -m compileall -q app tests

if gh repo view "$OWNER/$REPO" --json name >/dev/null 2>&1; then
  echo "STOP: $OWNER/$REPO already exists. Not overwriting or pushing." >&2
  exit 1
fi
if [ -d .git ]; then
  echo "STOP: .git already exists. Review current repository before publishing." >&2; exit 1
fi

echo "=== INIT LOCAL GIT REPO ==="
git init -b main
if [ -z "$(git config user.name || true)" ]; then
  git config user.name "Yugandhar Ethamukkala"
fi
if [ -z "$(git config user.email || true)" ]; then
  USER_ID="$(gh api user --jq .id)"
  git config user.email "${USER_ID}+${OWNER}@users.noreply.github.com"
fi
git add -A
git diff --cached --check
git --no-pager diff --cached --stat
git commit -m "feat: release Phase 1 checkout API, telemetry, tests and CI"

echo "=== CREATE PUBLIC GITHUB REPOSITORY + PUSH MAIN ==="
gh repo create "$OWNER/$REPO" \
  --public \
  --description "ReleaseShield: secure progressive delivery and automated recovery engineering lab" \
  --source=. \
  --remote=origin \
  --push

echo "=== VERIFY REMOTE REPO ==="
gh repo view "$OWNER/$REPO" --json name,visibility,url --jq '{name,visibility,url}'
git status --short --branch
echo "GitHub Actions status (may take a minute to start):"
gh run list --repo "$OWNER/$REPO" --limit 5 || true
echo "=== PUBLISHED. NEXT: REVIEW GITHUB ACTIONS CI CHECKS ==="
