#!/bin/bash
# Phase 4: Deploy OGX GenAI Studio playground
# - Detects cluster domain automatically
# - Applies OGXServer (with VLLM_API_TOKEN_1/2 as 'fake' placeholders)
# - Applies llama-stack-config with correct MaaS URLs
# - Waits for playground to be Ready
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PLAYGROUND_DIR="${REPO_ROOT}/04-playground"

echo "Phase 5: Playground Setup"

# Auto-detect cluster domain
CLUSTER_DOMAIN=$(oc get ingresses.config.openshift.io cluster \
  -o jsonpath='{.spec.domain}' 2>/dev/null)
echo "1. Detected cluster domain: ${CLUSTER_DOMAIN}"
echo "   MaaS URL: https://maas.${CLUSTER_DOMAIN}"

# Apply OGXServer (tokens set to 'fake' — will be patched in Phase 5)
echo "2. Applying OGXServer CR..."
oc apply -f "${PLAYGROUND_DIR}/ogxserver.yaml"

# Apply llama-stack-config with correct MaaS URLs for this cluster
echo "3. Applying llama-stack-config (with cluster domain substituted)..."
sed "s|maas\.apps\.ocp\.pvtxr\.sandbox3461\.opentlc\.com|maas.${CLUSTER_DOMAIN}|g" \
  "${PLAYGROUND_DIR}/llama-stack-config.yaml" | oc apply -f -

# Wait for OGXServer controller to create the deployment, then wait for Available
echo "4. Waiting for OGXServer controller to create lsd-genai-playground deployment..."
timeout 120 bash -c '
  until oc get deployment lsd-genai-playground -n models-as-a-service 2>/dev/null; do
    sleep 10
  done' || { echo "ERROR: lsd-genai-playground deployment not created. Check OGX controller."; exit 1; }

oc wait deployment lsd-genai-playground -n models-as-a-service \
  --for=condition=Available --timeout=180s

echo "5. Enabling HuggingFace downloads for RAG embedding model..."
for VAR in HF_HUB_OFFLINE TRANSFORMERS_OFFLINE HF_DATASETS_OFFLINE; do
  IDX=$(oc get ogxserver lsd-genai-playground -n models-as-a-service -o json | \
    python3 -c "import sys,json; e=json.load(sys.stdin)['spec']['workload']['overrides']['env']; \
    print(next((i for i,x in enumerate(e) if x['name']=='${VAR}'), -1))")
  if [[ "$IDX" -ge 0 ]]; then
    oc patch ogxserver lsd-genai-playground -n models-as-a-service --type=json \
      -p="[{\"op\":\"replace\",\"path\":\"/spec/workload/overrides/env/${IDX}\",\"value\":{\"name\":\"${VAR}\",\"value\":\"0\"}}]" \
      > /dev/null
    echo "   Set ${VAR}=0"
  fi
done

echo "Phase 5 complete: Playground deployed. API tokens set to 'fake' — will be replaced in Phase 6."
