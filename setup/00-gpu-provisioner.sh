#!/bin/bash
# Phase 0: Provision two GPU worker nodes (g6.2xlarge, NVIDIA L4) on AWS
# Uses: https://github.com/alezzandro/ocp-gpu-provisioner-aws
# Skip this phase if GPU nodes already exist: oc get nodes -l node-role.kubernetes.io/worker-gpu
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PROVISIONER_DIR="${REPO_ROOT}/ocp-gpu-provisioner-aws"

echo "Phase 0: GPU Node Provisioning"

# Skip if two GPU nodes already exist
EXISTING=$(oc get nodes -l node-role.kubernetes.io/worker-gpu --no-headers 2>/dev/null | grep -c "Ready" || true)
if [[ "$EXISTING" -ge 2 ]]; then
  echo "  ✓ Already have ${EXISTING} GPU node(s) in Ready state — skipping provisioning."
  echo "Phase 0 complete."
  exit 0
fi

echo "1. Cloning/updating ocp-gpu-provisioner-aws..."
if [[ -d "$PROVISIONER_DIR" ]]; then
  git -C "$PROVISIONER_DIR" pull --quiet
else
  git clone https://github.com/alezzandro/ocp-gpu-provisioner-aws.git "$PROVISIONER_DIR"
fi

echo "2. Installing Python provisioner..."
cd "$PROVISIONER_DIR"
python3 -m venv .venv
source .venv/bin/activate
pip install -e . --quiet

echo "3. Provisioning GPU MachineSet (g6.2xlarge)..."
ocp-gpu-provisioner --instance-type g6.2xlarge --replicas 1

echo "4. Scaling to 2 GPU nodes..."
GPU_MS=$(oc get machinesets -n openshift-machine-api --no-headers \
  -o custom-columns='NAME:.metadata.name' | grep gpu | head -1)
echo "   MachineSet: ${GPU_MS}"
oc scale machineset "$GPU_MS" -n openshift-machine-api --replicas=2

# Scale down any additional GPU MachineSets
oc get machinesets -n openshift-machine-api --no-headers \
  -o custom-columns='NAME:.metadata.name' | grep gpu | tail -n +2 | \
  xargs -I{} oc scale machineset {} -n openshift-machine-api --replicas=0 2>/dev/null || true

echo "5. Waiting for 2 GPU nodes to become Ready (up to 15 minutes)..."
TIMEOUT=900
ELAPSED=0
while true; do
  READY=$(oc get nodes -l node-role.kubernetes.io/worker-gpu --no-headers 2>/dev/null | grep -c "Ready" || true)
  echo "   GPU nodes Ready: ${READY}/2 (${ELAPSED}s / ${TIMEOUT}s)"
  if [[ "$READY" -ge 2 ]]; then
    echo "   ✓ Both GPU nodes are Ready."
    break
  fi
  if [[ "$ELAPSED" -ge "$TIMEOUT" ]]; then
    echo "ERROR: Timeout waiting for GPU nodes. Check MachineSet status:"
    echo "  oc get machinesets -n openshift-machine-api"
    exit 1
  fi
  sleep 30
  ELAPSED=$((ELAPSED + 30))
done

deactivate
cd "$REPO_ROOT"

echo "Phase 0 complete: 2× g6.2xlarge GPU nodes provisioned."
