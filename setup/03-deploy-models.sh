#!/bin/bash
# Phase 2: Deploy LLMInferenceServices and wait for both models to be Ready
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

echo "Phase 2: Deploy LLM Models"

echo "1. Creating RBAC (groups + service accounts)..."
oc apply -f "${REPO_ROOT}/01-rbac/"

echo "2. Applying LLMInferenceService definitions..."
oc apply -f "${REPO_ROOT}/02-models/"

echo "3. Waiting for gpt-oss-20b to be Ready (up to 25 minutes)..."
echo "   This takes 15-20 minutes for model weights to load from OCI registry."
TIMEOUT=1500
ELAPSED=0
while true; do
  STATUS=$(oc get llminferenceservice redhataigpt-oss-20b -n models-as-a-service \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "unknown")
  echo "   gpt-oss-20b: Ready=${STATUS} (${ELAPSED}s / ${TIMEOUT}s)"
  if [[ "$STATUS" == "True" ]]; then
    echo "   ✓ gpt-oss-20b is Ready."
    break
  fi
  if [[ "$ELAPSED" -ge "$TIMEOUT" ]]; then
    echo "ERROR: Timeout waiting for gpt-oss-20b. Check:"
    echo "  oc get llminferenceservice redhataigpt-oss-20b -n models-as-a-service"
    echo "  oc get pods -n models-as-a-service -l app.kubernetes.io/name=redhataigpt-oss-20b"
    exit 1
  fi
  sleep 30
  ELAPSED=$((ELAPSED + 30))
done

echo "4. Waiting for qwen3-8b-fp8 to be Ready (up to 25 minutes)..."
ELAPSED=0
while true; do
  STATUS=$(oc get llminferenceservice redhataiqwen3-8b-fp8-dynamic -n models-as-a-service \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "unknown")
  echo "   qwen3-8b-fp8: Ready=${STATUS} (${ELAPSED}s / ${TIMEOUT}s)"
  if [[ "$STATUS" == "True" ]]; then
    echo "   ✓ qwen3-8b-fp8 is Ready."
    break
  fi
  if [[ "$ELAPSED" -ge "$TIMEOUT" ]]; then
    echo "ERROR: Timeout waiting for qwen3-8b-fp8. Check:"
    echo "  oc get llminferenceservice redhataiqwen3-8b-fp8-dynamic -n models-as-a-service"
    exit 1
  fi
  sleep 30
  ELAPSED=$((ELAPSED + 30))
done

echo "Phase 2 complete: Both models serving."
