#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-or-crucible}"
command -v kind >/dev/null || { echo "error: 'kind' not found in PATH" >&2; exit 1; }

if kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
  kind delete cluster --name "$CLUSTER_NAME"
else
  echo ">> cluster '$CLUSTER_NAME' not found, nothing to do"
fi
