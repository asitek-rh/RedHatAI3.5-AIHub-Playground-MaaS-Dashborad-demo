#!/bin/bash
# Full automated setup for RHOAI Demo Cluster
# Usage:
#   bash setup/full-setup.sh          # run all phases from 0
#   bash setup/full-setup.sh 3        # resume from phase 3
#   bash setup/full-setup.sh 2 7      # run phases 2 through 7 only
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
START_PHASE="${1:-0}"
END_PHASE="${2:-9}"

# ── Authentication check ──────────────────────────────────────────────────
if ! oc auth can-i get nodes > /dev/null 2>&1; then
  echo "ERROR: Not logged in to OCP cluster or insufficient permissions."
  echo "       Run: oc login --token=<token> --server=https://api.<cluster>:6443"
  exit 1
fi
CLUSTER=$(oc whoami --show-server)
echo "========================================================"
echo " RHOAI Demo Cluster — Full Automated Setup"
echo " Cluster: ${CLUSTER}"
echo " Phases:  ${START_PHASE} → ${END_PHASE}"
echo " Estimated total time: ~70-90 minutes (fresh cluster)"
echo "========================================================"
echo ""

run_phase() {
  local num="$1"
  local name="$2"
  local script="$3"
  if [[ "$num" -ge "$START_PHASE" && "$num" -le "$END_PHASE" ]]; then
    echo "┌──────────────────────────────────────────────────────"
    echo "│ Phase ${num}: ${name}"
    echo "└──────────────────────────────────────────────────────"
    chmod +x "${SCRIPT_DIR}/${script}"
    bash "${SCRIPT_DIR}/${script}"
    echo ""
  else
    echo "[ Phase ${num} skipped (${name}) ]"
  fi
}

run_phase 0 "GPU Node Provisioning"             "00-gpu-provisioner.sh"
run_phase 1 "NVIDIA Operators"                  "01-install-operators.sh"
run_phase 2 "RHOAI + OLS + MCP Operators"       "02-install-rhoai.sh"
run_phase 3 "Deploy LLM Models"                 "03-deploy-models.sh"
run_phase 4 "MaaS Configuration"                "04-maas-config.sh"
run_phase 5 "Playground Setup"                  "05-playground.sh"
run_phase 6 "Generate API Keys"                 "06-generate-keys.sh"
run_phase 7 "OpenShift Lightspeed (OLS)"        "07-ols.sh"
run_phase 8 "OpenShift MCP Server"              "08-mcp.sh"
run_phase 9 "Goose Agent"                       "09-goose.sh"

echo "========================================================"
echo " Running health check..."
echo "========================================================"
bash "${SCRIPT_DIR}/health-check.sh"

echo ""
echo "========================================================"
echo " Optional extras:"
echo "   oc apply -f ${REPO_ROOT}/06-demo/demo-gpu-pending.yaml"
echo "   (creates intentional pending GPU pod for OLS demo)"
echo ""
echo " Run 'bash setup/show-credentials.sh' for all URLs and keys."
echo "========================================================"
