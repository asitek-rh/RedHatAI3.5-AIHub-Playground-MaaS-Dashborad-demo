#!/bin/bash
# Phase 3: Apply MaaS resources (ModelRefs, Subscriptions, AuthPolicies)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

echo "Phase 3: MaaS Configuration"

echo "1. Applying MaaS ModelRefs, Subscriptions, and AuthPolicies..."
oc apply -f "${REPO_ROOT}/03-maas/"

echo "2. Verifying MaaS subscriptions..."
oc get maassubscriptions -n models-as-a-service

echo "Phase 3 complete: MaaS configuration applied."
