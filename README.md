# RHOAI 3.5 Demo Cluster Configuration Backup

This repository contains the configuration backup and **fully automated restore** procedures for a Red Hat OpenShift AI 3.5 demo cluster. The cluster demonstrates enterprise-grade generative AI capabilities including model serving with governance via Models as a Service (MaaS), multi-model comparison in GenAI Studio playground, retrieval-augmented generation (RAG), AI-assisted cluster administration through OpenShift Lightspeed, external AI agent integration via Goose, and cluster introspection through the OpenShift MCP server. The setup uses two NVIDIA L4 GPUs to serve gpt-oss-20b and qwen3-8b-fp8 models simultaneously, with per-consumer subscription-based token quota enforcement.

---

Cluster: `api.ocp.pvtxr.sandbox3461.opentlc.com`  
OCP: 4.22.12 | RHOAI: 3.5.2 | GPU: 2× NVIDIA L4 (g6.2xlarge, AWS us-east-2)

---

## Quick Start — Full Automated Restore

```bash
# 1. Login to a fresh OCP cluster (Multi-Cloud, AWS)
oc login --token=<token> --server=https://api.<cluster>:6443

# 2. Clone this repo
git clone https://github.com/<org>/rhoai-demo-backup.git
cd rhoai-demo-backup

# 3. Run full automated setup (phases 0-9)
bash setup/full-setup.sh

# Or resume from a specific phase after a failure
bash setup/full-setup.sh 3

# Or run a specific range of phases
bash setup/full-setup.sh 2 7
```

**Estimated total time**: ~70-90 minutes on a fresh cluster (mostly model loading and operator installs).

---

## Setup Phases

| Phase | Script | Duration | Description |
|-------|--------|----------|-------------|
| 0 | `00-gpu-provisioner.sh` | 10-15 min | Provision 2× `g6.2xlarge` GPU nodes via AWS MachineSet |
| 1 | `01-install-operators.sh` | 10-15 min | Node Feature Discovery + NVIDIA GPU Operator + ClusterPolicy |
| 2 | `02-install-rhoai.sh` | 10-15 min | RHOAI operator, DataScienceCluster (MaaS+KServe+OGX), OLS operator, MCP lifecycle operator |
| 3 | `03-deploy-models.sh` | 15-20 min | LLMInferenceServices (gpt-oss-20b, qwen3-8b-fp8) + wait for Ready |
| 4 | `04-maas-config.sh` | 1 min | MaaSModelRefs, MaaSSubscriptions, MaaSAuthPolicies |
| 5 | `05-playground.sh` | 2-3 min | OGXServer + llama-stack-config (domain auto-detected) |
| 6 | `06-generate-keys.sh` | 1 min | Generate SA tokens as MaaS API keys, patch OGXServer |
| 7 | `07-ols.sh` | 2 min | Apply OLSConfig (OpenShift Lightspeed) |
| 8 | `08-mcp.sh` | 1 min | Deploy OpenShift MCP Server |
| 9 | `09-goose.sh` | 1 min | Write Goose agent config from generated keys |

### Operational Scripts

```bash
bash setup/health-check.sh       # verify all components are healthy
bash setup/show-credentials.sh   # display all URLs and API keys
```

---

## Prerequisites

- **Red Hat OpenShift Container Platform Cluster (Multi-Cloud)** on AWS with cluster-admin access
- `oc` CLI authenticated to the cluster
- `git`, `python3` (3.9+), `curl`, `jq` on PATH

> No pre-installed RHOAI required — Phase 2 installs all operators from scratch on a bare OCP cluster.

---

## What's in this repo

| Directory | Contents |
|-----------|----------|
| `setup/` | Automated setup scripts (Phases 0-9) |
| `01-rbac/` | OpenShift Groups (5) + ServiceAccounts (5) |
| `02-models/` | LLMInferenceService definitions (gpt-oss-20b, qwen3-8b-fp8) |
| `03-maas/` | MaaSSubscriptions (5) + MaaSAuthPolicies (5) + ModelRefs |
| `04-playground/` | OGXServer CR + llama-stack-config ConfigMap |
| `05-ols/` | OLSConfig (OpenShift Lightspeed) |
| `06-demo/` | demo-gpu-pending pod (optional OLS demo artifact) |
| `07-mcp/` | OpenShift MCP Server manifests |
| `secrets/` | Templates only — **never committed with real values** |
| `goose/` | Goose agent config (API key placeholder) |
| `docs/` | Runbooks: GPU provisioning, model deployment, API keys, demo guide |

---

## Key Design Decisions

**Cluster domain auto-detection**: All scripts detect the cluster domain via
`oc get ingresses.config.openshift.io cluster` — no hardcoded `sandbox3461` URLs.
The domain is substituted into YAML files at apply time using `sed`.

**API key automation**: MaaS API keys are generated as OCP service account tokens
(`oc create token`) with 30-day expiration. Re-run Phase 6 to rotate keys.
Keys are saved to `secrets/api-keys.env` (git-ignored).

**Idempotent phases**: Each phase can be re-run safely. `oc apply` is used throughout
(not `oc create`), and phases check for existing resources before provisioning.

---

## Models

| Model | Image | vLLM args | GPU |
|-------|-------|-----------|-----|
| gpt-oss-20b | `oci://registry.redhat.io/rhelai1/modelcar-gpt-oss-20b:1.5` | `--tool-call-parser openai` | L4 us-east-2a |
| qwen3-8b-fp8 | `oci://registry.redhat.io/rhelai1/modelcar-qwen3-8b-fp8-dynamic:1.5` | `--tool-call-parser hermes` | L4 us-east-2b |

## Subscriptions

| Subscription | Group | Model | Quota |
|-------------|-------|-------|-------|
| gpt-oss-demo-subscription | gpt-demo-users | gpt-oss-20b | 500 tokens/hr |
| gpt-oss-prod-subscription | gpt-prod-users | gpt-oss-20b | 1.5M tokens/hr |
| goose-subscription | goose-users | gpt-oss-20b | 500k tokens/hr |
| ols-subscription | ols-users | gpt-oss-20b | 500k tokens/hr |
| qwen-subscription | qwen-users | qwen3-8b-fp8 | 100k tokens/hr |

---

## Legacy Interactive Restore

The original `deploy.sh` (interactive, requires manual GUI steps) is kept for reference.
Prefer `setup/full-setup.sh` for all new deployments.

## Documentation

| Doc | Purpose |
|-----|---------|
| [docs/00-gpu-provisioning.md](docs/00-gpu-provisioning.md) | GPU node setup runbook (manual reference) |
| [docs/01-demo-guide.md](docs/01-demo-guide.md) | Presenter script and talking points |
| [docs/02-model-deployment-gui.md](docs/02-model-deployment-gui.md) | GUI steps for model deployment |
| [docs/03-api-key-generation.md](docs/03-api-key-generation.md) | Manual API key generation (reference) |
| [docs/04-playground-prompt.md](docs/04-playground-prompt.md) | RedHatSA system prompt setup |
