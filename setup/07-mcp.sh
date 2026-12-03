#!/bin/bash
# Phase 7: Deploy OpenShift MCP Server
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
MCP_DIR="${REPO_ROOT}/07-mcp"

echo "Phase 7: OpenShift MCP Server"

echo "1. Applying MCP server ConfigMap and Deployment..."
oc apply -f "${MCP_DIR}/openshift-mcp-server-config.yaml"
oc apply -f "${MCP_DIR}/mcpserver.yaml"

echo "2. Waiting for openshift-mcp-server deployment..."
oc wait deployment openshift-mcp-server -n models-as-a-service \
  --for=condition=Available --timeout=120s

echo "Phase 7 complete: OpenShift MCP Server deployed."
