#!/bin/bash
# Phase 2: Install RHOAI operator, configure DataScienceCluster (MaaS + KServe),
#           install OLS operator, install MCP lifecycle operator.
# This phase is required on a fresh OCP cluster before deploying models.
# Skip if RHOAI is already installed: oc get csv -n redhat-ods-operator | grep rhods
set -euo pipefail

echo "Phase 2: Install RHOAI and Supporting Operators"

# ── Skip check ────────────────────────────────────────────────────────────
if oc get csv -n redhat-ods-operator 2>/dev/null | grep -q "Succeeded"; then
  echo "  ✓ RHOAI operator already installed — skipping operator install."
  echo "    Ensuring DSC and DSCInitialization are configured..."
else

# ── RHOAI Operator ────────────────────────────────────────────────────────
echo "1. Installing RHOAI operator via OLM..."
oc apply -f - <<'EOF'
apiVersion: v1
kind: Namespace
metadata:
  name: redhat-ods-operator
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: redhat-ods-operator
  namespace: redhat-ods-operator
spec:
  targetNamespaces:
  - redhat-ods-operator
---
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: rhods-operator
  namespace: redhat-ods-operator
spec:
  channel: stable
  name: rhods-operator
  source: redhat-operators
  sourceNamespace: openshift-marketplace
EOF

echo "   Waiting for RHOAI CSV to succeed (5-10 minutes)..."
timeout 600 bash -c '
  until oc get csv -n redhat-ods-operator 2>/dev/null | grep -q "Succeeded"; do
    echo "   Waiting for RHOAI CSV..."
    sleep 30
  done'
echo "   ✓ RHOAI operator installed."

fi  # end skip check

# ── DSCInitialization ─────────────────────────────────────────────────────
echo "2. Applying DSCInitialization..."
oc apply -f - <<'EOF'
apiVersion: dscinitialization.opendatahub.io/v1
kind: DSCInitialization
metadata:
  name: default-dsci
spec:
  applicationsNamespace: redhat-ods-applications
  monitoring:
    managementState: Managed
    namespace: redhat-ods-monitoring
  serviceMesh:
    auth:
      audiences:
      - https://kubernetes.default.svc
    controlPlane:
      metricsCollection: Minimal
      name: data-science-smcp
      namespace: istio-system
    managementState: Managed
  trustedCABundle:
    customCABundle: ""
    managementState: Managed
EOF

echo "   Waiting for DSCInitialization to be ready..."
timeout 300 bash -c '
  until oc get dscinitializations.dscinitialization.opendatahub.io default-dsci \
    -o jsonpath="{.status.phase}" 2>/dev/null | grep -q "Ready"; do
    sleep 15
  done' || echo "   NOTE: DSCInitialization not yet Ready — continuing anyway."

# ── DataScienceCluster ────────────────────────────────────────────────────
echo "3. Applying DataScienceCluster (enabling KServe, MaaS, OGX, Dashboard)..."
oc apply -f - <<'EOF'
apiVersion: datasciencecluster.opendatahub.io/v1
kind: DataScienceCluster
metadata:
  name: default-dsc
spec:
  components:
    codeflare:
      managementState: Removed
    dashboard:
      managementState: Managed
    datasciencepipelines:
      managementState: Removed
    kserve:
      managementState: Managed
      serving:
        ingressGateway:
          certificate:
            type: SelfSigned
        managementState: Managed
        name: knative-serving
    maas:
      managementState: Managed
    modelmeshserving:
      managementState: Removed
    modelregistry:
      managementState: Removed
    ogx:
      managementState: Managed
    ray:
      managementState: Removed
    trainingoperator:
      managementState: Removed
    trustyai:
      managementState: Removed
    workbenches:
      managementState: Removed
EOF

echo "   Waiting for DataScienceCluster to be Ready (may take 5-10 minutes)..."
timeout 600 bash -c '
  until oc get datasciencecluster default-dsc \
    -o jsonpath="{.status.phase}" 2>/dev/null | grep -q "Ready"; do
    echo "   Waiting for DSC..."
    sleep 30
  done'
echo "   ✓ DataScienceCluster Ready."

# Verify models-as-a-service namespace was created by RHOAI
echo "   Verifying models-as-a-service namespace..."
timeout 120 bash -c '
  until oc get namespace models-as-a-service 2>/dev/null; do
    sleep 10
  done'
echo "   ✓ models-as-a-service namespace exists."

# ── OpenShift Lightspeed Operator ─────────────────────────────────────────
echo "4. Installing OpenShift Lightspeed operator..."
oc apply -f - <<'EOF'
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-lightspeed
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: openshift-lightspeed
  namespace: openshift-lightspeed
spec:
  targetNamespaces:
  - openshift-lightspeed
---
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: lightspeed-operator
  namespace: openshift-lightspeed
spec:
  channel: stable
  name: lightspeed-operator
  source: redhat-operators
  sourceNamespace: openshift-marketplace
EOF

echo "   Waiting for OLS CSV to succeed..."
timeout 300 bash -c '
  until oc get csv -n openshift-lightspeed 2>/dev/null | grep -q "Succeeded"; do
    sleep 20
  done'
echo "   ✓ OpenShift Lightspeed operator installed."

# ── MCP Lifecycle Operator ────────────────────────────────────────────────
echo "5. Installing MCP lifecycle operator (for MCPServer CRD)..."
oc apply -f https://github.com/kubernetes-sigs/mcp-lifecycle-operator/releases/latest/download/install.yaml \
  2>/dev/null || echo "   WARNING: MCP lifecycle operator install failed — MCPServer CR in Phase 8 may fail."

oc wait deployment mcp-lifecycle-operator-controller-manager \
  -n mcp-lifecycle-operator-system \
  --for=condition=Available --timeout=120s 2>/dev/null || \
  echo "   NOTE: MCP lifecycle operator deployment not yet available."

echo "Phase 2 complete: RHOAI, OLS, and MCP lifecycle operators installed."
