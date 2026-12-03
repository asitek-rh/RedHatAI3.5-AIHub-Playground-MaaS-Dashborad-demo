#!/bin/bash
# Display all URLs and credentials for the RHOAI demo cluster
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

CLUSTER_DOMAIN=$(oc get ingresses.config.openshift.io cluster \
  -o jsonpath='{.spec.domain}' 2>/dev/null)

SECRETS_ENV="${REPO_ROOT}/secrets/api-keys.env"
if [[ -f "$SECRETS_ENV" ]]; then
  source "$SECRETS_ENV"
fi

echo "========================================================"
echo " RHOAI Demo Cluster — URLs and Credentials"
echo "========================================================"
echo ""
PLAYGROUND_ROUTE=$(oc get route -n models-as-a-service \
  -o jsonpath='{.items[?(@.metadata.labels.ogx\.io\/server=="lsd-genai-playground")].spec.host}' \
  2>/dev/null || echo "not-yet-available")

echo "Cluster:          https://console-openshift-console.${CLUSTER_DOMAIN}"
echo "RHOAI Dashboard:  https://rhods-dashboard-redhat-ods-applications.${CLUSTER_DOMAIN}"
echo "GenAI Playground: https://${PLAYGROUND_ROUTE}"
echo "MaaS endpoint:    https://maas.${CLUSTER_DOMAIN}"
echo "OLS:              https://lightspeed-app-openshift-lightspeed.${CLUSTER_DOMAIN}"
echo ""
echo "── API Keys ─────────────────────────────────────────────"
if [[ -f "$SECRETS_ENV" ]]; then
  echo "playground-demo-key: ${PLAYGROUND_DEMO_KEY:0:40}..."
  echo "playground-prod-key: ${PLAYGROUND_PROD_KEY:0:40}..."
  echo "goose-key:           ${GOOSE_KEY:0:40}..."
  echo "ols-key:             ${OLS_KEY:0:40}..."
  echo "qwen-key:            ${QWEN_KEY:0:40}..."
else
  echo "(secrets/api-keys.env not found — run Phase 5 first)"
fi
echo ""
echo "── Goose ────────────────────────────────────────────────"
echo "Config:  ~/.config/goose/config.yaml"
echo "MaaS URL: https://maas.${CLUSTER_DOMAIN}"
echo ""
echo "── GPU Nodes ────────────────────────────────────────────"
oc get nodes -l node-role.kubernetes.io/worker-gpu \
  -o custom-columns='NODE:.metadata.name,INSTANCE:.metadata.labels.node\.kubernetes\.io/instance-type,GPU:.status.capacity.nvidia\.com/gpu' \
  2>/dev/null || echo "(GPU nodes not found)"
echo "========================================================"
