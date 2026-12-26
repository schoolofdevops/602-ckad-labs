#!/usr/bin/env bash
# labs/m5/setup.sh: create or reset the m5 practice cluster and the working folder of the volumes lab.
#
# One kind node with the node image the hub pins. kind ships a StorageClass named standard (rancher local-path,
# volumeBindingMode WaitForFirstConsumer); the lab uses it in Part 4 and in the first optional section.
# It writes the manifests the lab supplies into labs/m5/work/ (rebuilt on every run) and makes the namespace m5-lab.
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
# Refuse to be sourced: sourcing would leave set -euo pipefail in your shell and exit would close it.
(return 0 2>/dev/null) && { echo "setup: run this with bash (bash labs/m5/setup.sh), do not source it" >&2; return 1; }
set -euo pipefail

CLUSTER=ckad-m5
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the m5 lab folder: the script removes and rebuilds the folder work/ next to it.
# answers/pv.yaml exists only in labs/m5.
[ -f "$HERE/setup.sh" ] && [ -f "$HERE/answers/pv.yaml" ] || { echo "setup: run this script as a file (bash labs/m5/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

echo "setup: making your working folder labs/m5/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK"

# Supplied: the Pod that mounts the claim (Part 3).
cat > "$WORK/consumer.yaml" <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: consumer
spec:
  containers:
  - name: app
    image: busybox:1.37.0
    command: ["sleep", "3600"]
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: pvc-data
EOF

# Supplied: two claims that stay Pending (Part 4).
cat > "$WORK/pvc-pending.yaml" <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-big
spec:
  storageClassName: manual
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 5Gi
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-default
spec:
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 100Mi
EOF

# Supplied: a claim with no StorageClass written, and a Pod that uses it (first optional section).
cat > "$WORK/auto-claim.yaml" <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-auto
spec:
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 100Mi
EOF
cat > "$WORK/auto-pod.yaml" <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: auto-pod
spec:
  containers:
  - name: app
    image: busybox:1.37.0
    command: ["sleep", "3600"]
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: pvc-auto
EOF

echo "setup: creating cluster $CLUSTER (1 node), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
EOK

echo "setup: creating the namespace m5-lab and making it the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m5-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m5-lab >/dev/null
kubectl --context "kind-$CLUSTER" wait --for=condition=Ready node --all --timeout=120s >/dev/null

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
K="kubectl --context kind-$CLUSTER"
check "the node is Ready" "$K get nodes --no-headers | grep -q ' Ready '"
check "the node runs Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "the namespace m5-lab exists" "$K get namespace m5-lab"
check "your context uses the namespace m5-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m5-lab ]"
check "the StorageClass standard exists and waits for the first consumer" "[ \"\$($K get storageclass standard -o jsonpath='{.volumeBindingMode}')\" = WaitForFirstConsumer ]"
check "the supplied manifests are in labs/m5/work" "[ -f \"$WORK/consumer.yaml\" ] && [ -f \"$WORK/pvc-pending.yaml\" ] && [ -f \"$WORK/auto-claim.yaml\" ] && [ -f \"$WORK/auto-pod.yaml\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m5-lab."
