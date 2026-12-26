#!/usr/bin/env bash
# labs/m12/setup.sh: create or reset the m12 practice cluster and the working copy of the lab files.
#
# One kind node with the node image the hub pins. It makes the namespace m12-lab and sets it as the default
# namespace of your context, pulls the two images the lab uses into the node, copies the lab files into
# labs/m12/work (rebuilt on every run), and creates a Role named pod-reader with a RoleBinding that gives it to
# a ServiceAccount named app-sa. The ServiceAccount itself is yours to create in the lab. Roles are Day 13.
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m12
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/starter/caller.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m12/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

echo "setup: making your working copy in labs/m12/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK"
cp "$HERE"/starter/*.yaml "$WORK/"

echo "setup: creating cluster $CLUSTER (1 node), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
EOK

echo "setup: creating the namespace m12-lab and making it the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m12-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m12-lab >/dev/null
kubectl --context "kind-$CLUSTER" wait --for=condition=Ready node --all --timeout=120s >/dev/null

echo "setup: pulling curlimages/curl:8.11.1 and nginx:1.29-alpine into the node"
docker exec "$CLUSTER-control-plane" crictl pull docker.io/curlimages/curl:8.11.1 >/dev/null 2>&1 || echo "setup: warning: the node could not pull curl now; the first Pod will pull it" >&2
docker exec "$CLUSTER-control-plane" crictl pull docker.io/library/nginx:1.29-alpine >/dev/null 2>&1 || echo "setup: warning: the node could not pull nginx now; the first Pod will pull it" >&2

echo "setup: creating the Role pod-reader and binding it to the ServiceAccount app-sa in m12-lab"
kubectl --context "kind-$CLUSTER" -n m12-lab apply -f - >/dev/null <<'EOR'
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-reader
rules:
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: pod-reader
subjects:
- kind: ServiceAccount
  name: app-sa
  namespace: m12-lab
roleRef:
  kind: Role
  name: pod-reader
  apiGroup: rbac.authorization.k8s.io
EOR

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
K="kubectl --context kind-$CLUSTER"
check "the node is Ready" "$K get nodes --no-headers | grep -q ' Ready '"
check "the node runs Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "the namespace m12-lab exists" "$K get namespace m12-lab"
check "your context uses the namespace m12-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m12-lab ]"
check "the RoleBinding pod-reader exists" "$K -n m12-lab get rolebinding pod-reader"
check "the lab file caller.yaml is in labs/m12/work" "[ -f \"$WORK/caller.yaml\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m12-lab."
