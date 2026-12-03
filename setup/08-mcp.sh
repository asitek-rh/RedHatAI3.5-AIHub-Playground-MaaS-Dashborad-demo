#!/bin/bash
# Phase 7: Deploy OpenShift MCP Server
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
MCP_DIR="${REPO_ROOT}/07-mcp"

echo "Phase 8: OpenShift MCP Server"

echo "1. Applying MCP server ConfigMap and MCPServer CR..."
oc apply -f "${MCP_DIR}/openshift-mcp-server-config.yaml"
oc apply -f "${MCP_DIR}/mcpserver.yaml"

echo "2. Waiting for MCPServer controller to create the deployment..."
timeout 90 bash -c '
  until oc get deployment openshift-mcp-server -n models-as-a-service 2>/dev/null; do
    sleep 10
  done' || { echo "ERROR: openshift-mcp-server deployment not created. Check MCP lifecycle operator."; exit 1; }

oc wait deployment openshift-mcp-server -n models-as-a-service \
  --for=condition=Available --timeout=120s

echo "Phase 8 complete: OpenShift MCP Server deployed."
