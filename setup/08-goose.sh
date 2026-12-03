#!/bin/bash
# Phase 8: Configure Goose agent
# Reads GOOSE_KEY from secrets/api-keys.env (generated in Phase 5)
# Updates goose/config.yaml and installs to ~/.config/goose/config.yaml
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
GOOSE_CONFIG="${REPO_ROOT}/goose/config.yaml"
GOOSE_DEST="${HOME}/.config/goose/config.yaml"
SECRETS_ENV="${REPO_ROOT}/secrets/api-keys.env"

echo "Phase 8: Goose Agent"

# Auto-detect cluster domain
CLUSTER_DOMAIN=$(oc get ingresses.config.openshift.io cluster \
  -o jsonpath='{.spec.domain}' 2>/dev/null)

# Load API keys
if [[ -f "$SECRETS_ENV" ]]; then
  source "$SECRETS_ENV"
  GOOSE_API_KEY="${GOOSE_KEY}"
  echo "1. Loaded GOOSE_KEY from secrets/api-keys.env"
else
  echo "ERROR: secrets/api-keys.env not found. Run Phase 5 first."
  exit 1
fi

echo "2. Installing Goose config to ${GOOSE_DEST}..."
mkdir -p "$(dirname "$GOOSE_DEST")"

sed \
  -e "s|<GOOSE_API_KEY>|${GOOSE_API_KEY}|g" \
  -e "s|maas\.apps\.ocp\.pvtxr\.sandbox3461\.opentlc\.com|maas.${CLUSTER_DOMAIN}|g" \
  "$GOOSE_CONFIG" > "$GOOSE_DEST"

echo "   ✓ Goose config written to ${GOOSE_DEST}"
echo "   Provider: custom_redhataigpt-oss-20b"
echo "   Host: https://maas.${CLUSTER_DOMAIN}"

echo "Phase 8 complete: Goose agent configured."
echo ""
echo "Test Goose with: goose session"
