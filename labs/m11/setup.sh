#!/usr/bin/env bash
# labs/m11/setup.sh: create or reset the m11 practice cluster.
#
# One control plane node and two workers on kind, with the node image the hub pins. It makes the namespace
# m11-lab the default of your kubectl context, copies the files the lab supplies from labs/m11/starter into
# labs/m11/work (rebuilt on every run), and pulls the two images the lab uses into the worker nodes, so no Pod
# waits on a download. It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail
CLUSTER=ckad-m11
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/starter/oom.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m11/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"
for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing any earlier $CLUSTER cluster"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

echo "setup: copying the files of the lab into labs/m11/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK"
cp "$HERE"/starter/*.yaml "$WORK"/

echo "setup: creating cluster $CLUSTER (3 nodes), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
- role: worker
- role: worker
EOK

echo "setup: creating the namespace m11-lab and making it the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m11-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m11-lab >/dev/null
kubectl --context "kind-$CLUSTER" wait --for=condition=Ready node --all --timeout=120s >/dev/null

echo "setup: pulling nginx:1.29-alpine and python:3.12-alpine into the worker nodes"
pids=()
for n in "$CLUSTER-worker" "$CLUSTER-worker2"; do
  ( docker exec "$n" crictl pull docker.io/library/nginx:1.29-alpine >/dev/null 2>&1 &&
    docker exec "$n" crictl pull docker.io/library/python:3.12-alpine >/dev/null 2>&1 ) & pids+=($!)
done
for p in "${pids[@]}"; do wait "$p" || echo "setup: warning: a node could not pull an image now; the first Pod on it will pull it" >&2; done

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
K="kubectl --context kind-$CLUSTER"
check "3 nodes are Ready" "[ \"\$($K get nodes --no-headers | grep -c ' Ready ')\" = 3 ]"
check "nodes run Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "the namespace m11-lab exists" "$K get namespace m11-lab"
check "your context uses the namespace m11-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m11-lab ]"
check "the files of the lab are in labs/m11/work" "[ -f \"$WORK/limitrange.yaml\" ] && [ -f \"$WORK/oom.yaml\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi
echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m11-lab."
