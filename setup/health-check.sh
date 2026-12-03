#!/bin/bash
# Health check for all RHOAI demo components
set -euo pipefail

PASS=0
FAIL=0

check() {
  local name="$1"
  local cmd="$2"
  local expected="${3:-}"
  if result=$(eval "$cmd" 2>/dev/null); then
    if [[ -z "$expected" ]] || echo "$result" | grep -q "$expected"; then
      echo "  ✓ ${name}"
      PASS=$((PASS + 1))
    else
      echo "  ✗ ${name} (expected '${expected}', got '${result}')"
      FAIL=$((FAIL + 1))
    fi
  else
    echo "  ✗ ${name} (command failed)"
    FAIL=$((FAIL + 1))
  fi
}

echo "========================================================"
echo " RHOAI Demo Health Check"
echo "========================================================"

echo ""
echo "── GPU Nodes ────────────────────────────────────────────"
check "GPU node 1 Ready" \
  "oc get nodes -l node-role.kubernetes.io/worker-gpu --no-headers | grep -c Ready" "1"
check "GPU node 2 Ready" \
  "oc get nodes -l node-role.kubernetes.io/worker-gpu --no-headers | grep -c Ready" "2"
check "nvidia.com/gpu resource on GPU nodes" \
  "oc get nodes -l node-role.kubernetes.io/worker-gpu -o jsonpath='{.items[0].status.capacity.nvidia\.com/gpu}'" "1"

echo ""
echo "── Models ───────────────────────────────────────────────"
check "gpt-oss-20b LLMInferenceService Ready" \
  "oc get llminferenceservice redhataigpt-oss-20b -n models-as-a-service -o jsonpath='{.status.conditions[?(@.type==\"Ready\")].status}'" "True"
check "qwen3-8b-fp8 LLMInferenceService Ready" \
  "oc get llminferenceservice redhataiqwen3-8b-fp8-dynamic -n models-as-a-service -o jsonpath='{.status.conditions[?(@.type==\"Ready\")].status}'" "True"
check "gpt-oss-20b pod Running" \
  "oc get pods -n models-as-a-service -l app.kubernetes.io/name=redhataigpt-oss-20b --no-headers | grep -c '2/2.*Running'"
check "qwen3-8b pod Running" \
  "oc get pods -n models-as-a-service -l app.kubernetes.io/name=redhataiqwen3-8b-fp8-dynamic --no-headers | grep -c '2/2.*Running'"

echo ""
echo "── MaaS ─────────────────────────────────────────────────"
check "MaaS subscriptions (5)" \
  "oc get maassubscriptions -n models-as-a-service --no-headers | wc -l | tr -d ' '" "5"
check "MaaS auth policies (5)" \
  "oc get maasauthpolicies -n models-as-a-service --no-headers | wc -l | tr -d ' '" "5"
check "playground-demo-secret exists" \
  "oc get secret playground-demo-secret -n models-as-a-service -o name"
check "gpt-oss-maas-key secret exists" \
  "oc get secret gpt-oss-maas-key -n openshift-lightspeed -o name"

echo ""
echo "── Playground ───────────────────────────────────────────"
check "lsd-genai-playground Available" \
  "oc get deployment lsd-genai-playground -n models-as-a-service -o jsonpath='{.status.conditions[?(@.type==\"Available\")].status}'" "True"
check "OGXServer phase Ready" \
  "oc get ogxserver lsd-genai-playground -n models-as-a-service -o jsonpath='{.status.phase}'" "Ready"
check "pgvector Running" \
  "oc get pods -n models-as-a-service -l app=genai-pgvector --no-headers | grep -c Running"

echo ""
echo "── RHOAI Operator ───────────────────────────────────────"
check "rhods-operator Running" \
  "oc get pods -n redhat-ods-operator -l name=rhods-operator --no-headers | grep -c '1/1.*Running'"

echo ""
echo "── OpenShift Lightspeed ─────────────────────────────────"
check "OLS pod Running" \
  "oc get pods -n openshift-lightspeed --no-headers | grep -c Running"

echo ""
echo "── MCP Server ───────────────────────────────────────────"
check "openshift-mcp-server Available" \
  "oc get deployment openshift-mcp-server -n models-as-a-service -o jsonpath='{.status.conditions[?(@.type==\"Available\")].status}'" "True"

echo ""
echo "========================================================"
echo " Results: ${PASS} passed, ${FAIL} failed"
echo "========================================================"

[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
