#!/bin/bash
# Phase 1: Install NFD and NVIDIA GPU Operator, create ClusterPolicy
set -euo pipefail

echo "Phase 1: NVIDIA Operators"

# ── Node Feature Discovery ─────────────────────────────────────────────────
echo "1. Installing Node Feature Discovery (NFD) Operator..."
oc apply -f - <<'EOF'
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-nfd
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: openshift-nfd
  namespace: openshift-nfd
spec:
  targetNamespaces:
  - openshift-nfd
---
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: nfd
  namespace: openshift-nfd
spec:
  channel: stable
  name: nfd
  source: redhat-operators
  sourceNamespace: openshift-marketplace
EOF

echo "   Waiting for NFD CSV to succeed..."
oc wait csv -n openshift-nfd \
  -l operators.coreos.com/nfd.openshift-nfd="" \
  --for=jsonpath='{.status.phase}'=Succeeded --timeout=300s

echo "   Creating NFD instance..."
oc apply -f - <<'EOF'
apiVersion: nfd.openshift.io/v1
kind: NodeFeatureDiscovery
metadata:
  name: nfd-instance
  namespace: openshift-nfd
spec:
  operand:
    image: registry.redhat.io/openshift4/ose-node-feature-discovery-rhel9
    imagePullPolicy: Always
  workerConfig:
    configData: |
      core:
        sleepInterval: 60s
      sources:
        pci:
          deviceClassWhitelist:
          - "0302"
          - "0300"
          deviceLabelFields:
          - vendor
EOF

# ── NVIDIA GPU Operator ────────────────────────────────────────────────────
echo "2. Installing NVIDIA GPU Operator..."
oc apply -f - <<'EOF'
apiVersion: v1
kind: Namespace
metadata:
  name: nvidia-gpu-operator
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: nvidia-gpu-operator
  namespace: nvidia-gpu-operator
spec:
  targetNamespaces:
  - nvidia-gpu-operator
---
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: gpu-operator-certified
  namespace: nvidia-gpu-operator
spec:
  channel: v24.9
  name: gpu-operator-certified
  source: certified-operators
  sourceNamespace: openshift-marketplace
EOF

echo "   Waiting for NVIDIA GPU Operator CSV to succeed..."
oc wait csv -n nvidia-gpu-operator \
  -l operators.coreos.com/gpu-operator-certified.nvidia-gpu-operator="" \
  --for=jsonpath='{.status.phase}'=Succeeded --timeout=600s

# ── ClusterPolicy ──────────────────────────────────────────────────────────
echo "3. Waiting 30s for NFD to label GPU nodes before creating ClusterPolicy..."
sleep 30

echo "   Creating ClusterPolicy (installs NVIDIA drivers — 5-10 minutes)..."
oc apply -f - <<'EOF'
apiVersion: nvidia.com/v1
kind: ClusterPolicy
metadata:
  name: gpu-cluster-policy
spec:
  operator:
    defaultRuntime: crio
  driver:
    enabled: true
  toolkit:
    enabled: true
  devicePlugin:
    enabled: true
  dcgmExporter:
    enabled: true
  gfd:
    enabled: true
  nodeStatusExporter:
    enabled: true
  validator:
    plugin:
      env:
      - name: WITH_WORKLOAD
        value: "true"
EOF

echo "   Waiting for ClusterPolicy to be ready..."
oc wait clusterpolicy gpu-cluster-policy \
  --for=jsonpath='{.status.state}'=ready --timeout=600s

echo "   Verifying nvidia.com/gpu resource on nodes..."
oc get nodes -l node-role.kubernetes.io/worker-gpu \
  -o custom-columns='NODE:.metadata.name,GPU:.status.capacity.nvidia\.com/gpu'

echo "Phase 1 complete: NVIDIA drivers and device plugin ready."
