# GPU Node Provisioning — RHOAI Demo Cluster

This runbook covers adding GPU worker nodes to a Red Hat OpenShift Container Platform (Multi-Cloud)
cluster on AWS. It is **Step 0** of the full restore flow and must be completed before `deploy.sh`.

The cluster requires **two GPU nodes** (AWS `g6.2xlarge`, NVIDIA L4) to run gpt-oss-20b and
qwen3-8b-fp8 simultaneously. Each model runs on a dedicated GPU node.

---

## Prerequisites

- OCP 4.22+ cluster on AWS with cluster-admin access and active `oc` session
- Python 3.9+ on the local machine
- `git`, `curl`, `jq` on PATH
- The cluster must have an existing worker MachineSet in `openshift-machine-api` (true for any
  RHDP/ROSA/IPI cluster — the provisioner clones it)

---

## Phase 0A: Provision GPU Worker Nodes

The GPU nodes are added via the
[`ocp-gpu-provisioner-aws`](https://github.com/alezzandro/ocp-gpu-provisioner-aws) Python CLI tool.
It reads the existing worker MachineSet, clones it with the target GPU instance type, and applies
it via the OCP Machine API so AWS provisions the EC2 instance automatically.

### Step 1 — Clone and install the provisioner

```bash
git clone https://github.com/alezzandro/ocp-gpu-provisioner-aws.git
cd ocp-gpu-provisioner-aws
python3 -m venv .venv
source .venv/bin/activate
pip install -e .
```

### Step 2 — Provision the first GPU node

```bash
ocp-gpu-provisioner --instance-type g6.2xlarge --replicas 1
```

This creates a new MachineSet named `*-gpu` with `node-role.kubernetes.io/worker-gpu` label.
AWS launches the `g6.2xlarge` EC2 instance. The node appears in OCP within 5-10 minutes.

### Step 3 — Scale to two GPU nodes

The provisioner creates one MachineSet per AZ. Scale the first one to 2 replicas to get nodes in
two AZs (required for the two models to land on separate nodes):

```bash
# Find the GPU MachineSet name
GPU_MS=$(oc get machinesets -n openshift-machine-api --no-headers \
  -o custom-columns='NAME:.metadata.name' | grep gpu | head -1)

# Scale to 2 replicas (adds second GPU node in a different AZ)
oc scale machineset "$GPU_MS" -n openshift-machine-api --replicas=2

echo "Using MachineSet: $GPU_MS"
```

Scale down any other GPU MachineSets that were created to 0:

```bash
oc get machinesets -n openshift-machine-api --no-headers \
  -o custom-columns='NAME:.metadata.name' | grep gpu | tail -n +2 | \
  xargs -I{} oc scale machineset {} -n openshift-machine-api --replicas=0
```

### Step 4 — Wait for both nodes to become Ready

```bash
watch oc get nodes -l node-role.kubernetes.io/worker-gpu
```

Both nodes must show `STATUS=Ready` before proceeding. This takes **5-10 minutes** per node.

Expected output when ready:

```
NAME                                         STATUS   ROLES               AGE
ip-10-0-4-212.us-east-2.compute.internal    Ready    worker,worker-gpu   8m
ip-10-0-49-73.us-east-2.compute.internal   Ready    worker,worker-gpu   3m
```

```bash
deactivate   # exit Python venv
```

---

## Phase 0B: Install GPU Operators

The GPU nodes are ready but cannot serve models yet — the OS needs NVIDIA drivers and Kubernetes
needs to discover the `nvidia.com/gpu` schedulable resource. Two operators handle this.

### Step 5 — Install Node Feature Discovery (NFD) Operator

NFD scans hardware features and labels GPU nodes. Install via OperatorHub or CLI:

```bash
cat <<'EOF' | oc apply -f -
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
```

Wait for the CSV to succeed:

```bash
oc wait csv -n openshift-nfd \
  -l operators.coreos.com/nfd.openshift-nfd="" \
  --for=jsonpath='{.status.phase}'=Succeeded --timeout=300s
```

Create the NFD instance:

```bash
cat <<'EOF' | oc apply -f -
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
```

### Step 6 — Install NVIDIA GPU Operator

```bash
cat <<'EOF' | oc apply -f -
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
```

Wait for the CSV:

```bash
oc wait csv -n nvidia-gpu-operator \
  -l operators.coreos.com/gpu-operator-certified.nvidia-gpu-operator="" \
  --for=jsonpath='{.status.phase}'=Succeeded --timeout=600s
```

### Step 7 — Create ClusterPolicy

Wait 30 seconds for NFD to label the GPU nodes, then create the ClusterPolicy:

```bash
sleep 30

cat <<'EOF' | oc apply -f -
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
```

Wait for the ClusterPolicy to be ready (NVIDIA drivers install on GPU nodes — **5-10 minutes**):

```bash
oc wait clusterpolicy gpu-cluster-policy \
  --for=jsonpath='{.status.state}'=ready --timeout=600s
```

---

## Verification

Confirm both GPU nodes have the `nvidia.com/gpu` resource:

```bash
oc get nodes -l node-role.kubernetes.io/worker-gpu \
  -o custom-columns='NODE:.metadata.name,GPU:.status.capacity.nvidia\.com/gpu,STATUS:.status.conditions[-1].type'
```

Expected output:

```
NODE                                        GPU   STATUS
ip-10-0-4-212.us-east-2.compute.internal   1     Ready
ip-10-0-49-73.us-east-2.compute.internal   1     Ready
```

Confirm NVIDIA driver version and CUDA:

```bash
oc get nodes -l node-role.kubernetes.io/worker-gpu \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.metadata.labels.nvidia\.com/gpu\.product}{"\t"}{.metadata.labels.nvidia\.com/cuda\.driver-version\.full}{"\n"}{end}'
```

---

## Cluster-Specific Notes (sandbox3461)

| Item | Value |
|------|-------|
| Instance type | `g6.2xlarge` (8 vCPU, 32 GiB RAM, 1× NVIDIA L4 22.5 GiB) |
| AZ — node 1 | us-east-2a (`ip-10-0-4-212`) |
| AZ — node 2 | us-east-2b (`ip-10-0-49-73`) |
| NVIDIA driver | 595.91.07 |
| CUDA runtime | 13.2 |
| GPU memory | 23034 MiB per node |

---

## Next Step

Once both GPU nodes are verified Ready with `nvidia.com/gpu=1`, proceed to the RHOAI configuration:

```bash
bash deploy.sh
```

See [deploy.sh](../deploy.sh) for the full 10-step restore flow.
