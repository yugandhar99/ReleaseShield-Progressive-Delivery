#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
for tool in kind kubectl docker curl python3; do
  command -v "$tool" >/dev/null || { echo "$tool missing; Kind test is optional in Phase 1"; exit 1; }
done
docker info >/dev/null
if ! kind get clusters | grep -Fxq releaseshield-lab; then
  kind create cluster --name releaseshield-lab
fi
docker build -t releaseshield:phase1 .
kind load docker-image releaseshield:phase1 --name releaseshield-lab
kubectl --context kind-releaseshield-lab apply -k k8s/base
kubectl --context kind-releaseshield-lab -n releaseshield rollout restart deployment/releaseshield-api
kubectl --context kind-releaseshield-lab -n releaseshield rollout status deployment/releaseshield-api --timeout=120s
kubectl --context kind-releaseshield-lab -n releaseshield get deployment,pod,service
bash scripts/kind_http_smoke.sh
echo 'Kind deployment ready; optional local forwarding:'
echo 'kubectl --context kind-releaseshield-lab -n releaseshield port-forward svc/releaseshield-api 18080:80'
echo 'To clean up: kind delete cluster --name releaseshield-lab'
