#!/bin/bash
# Phase 6: Deploy OpenShift Lightspeed (OLS)
# Auto-detects cluster domain and updates the MaaS URL before applying.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
OLS_DIR="${REPO_ROOT}/05-ols"

echo "Phase 7: OpenShift Lightspeed (OLS)"

CLUSTER_DOMAIN=$(oc get ingresses.config.openshift.io cluster \
  -o jsonpath='{.spec.domain}' 2>/dev/null)
echo "1. Cluster domain: ${CLUSTER_DOMAIN}"

echo "2. Applying OLSConfig (with cluster domain substituted)..."
sed "s|maas\.apps\.ocp\.pvtxr\.sandbox3461\.opentlc\.com|maas.${CLUSTER_DOMAIN}|g" \
  "${OLS_DIR}/olsconfig.yaml" | oc apply -f -

echo "3. Waiting for OLS deployment to be Available..."
timeout 60 bash -c '
  until oc get deployment ols-app -n openshift-lightspeed 2>/dev/null; do
    sleep 10
  done' || true

oc wait deployment ols-app -n openshift-lightspeed \
  --for=condition=Available --timeout=300s 2>/dev/null || {
  echo "   NOTE: OLS deployment not yet Available. Check:"
  echo "   oc get pods -n openshift-lightspeed"
}

echo "Phase 7 complete: OpenShift Lightspeed deployed."
