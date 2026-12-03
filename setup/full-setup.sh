#!/bin/bash
# Full automated setup for RHOAI Demo Cluster
# Usage:
#   bash setup/full-setup.sh          # run all phases from 0
#   bash setup/full-setup.sh 3        # resume from phase 3
#   bash setup/full-setup.sh 2 7      # run phases 2 through 7 only
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
START_PHASE="${1:-0}"
END_PHASE="${2:-8}"

echo "========================================================"
echo " RHOAI Demo Cluster — Full Automated Setup"
echo " Phases: ${START_PHASE} → ${END_PHASE}"
echo " Estimated total time: ~55-70 minutes"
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
    bash "${SCRIPT_DIR}/${script}"
    echo ""
  else
    echo "[ Phase ${num} skipped (${name}) ]"
  fi
}

run_phase 0 "GPU Node Provisioning"             "00-gpu-provisioner.sh"
run_phase 1 "NVIDIA Operators"                  "01-install-operators.sh"
run_phase 2 "Deploy LLM Models"                 "02-deploy-models.sh"
run_phase 3 "MaaS Configuration"                "03-maas-config.sh"
run_phase 4 "Playground Setup"                  "04-playground.sh"
run_phase 5 "Generate API Keys"                 "05-generate-keys.sh"
run_phase 6 "OpenShift Lightspeed (OLS)"        "06-ols.sh"
run_phase 7 "OpenShift MCP Server"              "07-mcp.sh"
run_phase 8 "Goose Agent"                       "08-goose.sh"

echo "========================================================"
echo " Setup complete! Running health check..."
echo "========================================================"
bash "${SCRIPT_DIR}/health-check.sh"
echo ""
echo " Run 'bash setup/show-credentials.sh' to display URLs and API keys."
echo "========================================================"
