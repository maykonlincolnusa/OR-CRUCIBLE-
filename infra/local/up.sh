#!/usr/bin/env bash
# One-command local reproduction: Kind cluster + agent-worker + zero-trust baseline.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CLUSTER_NAME="${CLUSTER_NAME:-or-crucible}"
IMAGE="${IMAGE:-agent-worker:dev}"

for bin in docker kind kubectl; do
  command -v "$bin" >/dev/null || { echo "error: '$bin' not found in PATH" >&2; exit 1; }
done

if kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
  echo ">> cluster '$CLUSTER_NAME' already exists"
else
  echo ">> creating kind cluster '$CLUSTER_NAME'"
  kind create cluster --name "$CLUSTER_NAME" --config "$ROOT/infra/local/kind-config.yaml" --wait 120s
fi

kubectl config use-context "kind-$CLUSTER_NAME" >/dev/null

echo ">> building $IMAGE"
docker build -t "$IMAGE" "$ROOT/services/agent-worker"

echo ">> loading $IMAGE into kind"
kind load docker-image "$IMAGE" --name "$CLUSTER_NAME"

echo ">> applying deploy/environments/local"
kubectl apply -k "$ROOT/deploy/environments/local"

kubectl -n crucible-workloads rollout status deployment/agent-worker --timeout=180s

cat <<EOF

OR-CRUCIBLE local cluster ready.
  kubectl -n crucible-workloads get pods
  kubectl -n crucible-workloads port-forward svc/agent-worker 8080:80
  curl -s localhost:8080/healthz
EOF
