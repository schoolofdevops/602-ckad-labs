#!/usr/bin/env bash
# labs/m14/setup.sh: create or reset the m14 practice cluster.
#
# One node on kind, with the node image the hub pins. It makes the namespace m14-lab the default of your kubectl
# context, copies the files the lab supplies from labs/m14/starter into labs/m14/work (rebuilt on every run), and
# pulls the image busybox:1.37.0 into the node, so no Pod waits on a download. It ends with its own checks and
# stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail
CLUSTER=ckad-m14
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/starter/caps.yaml" ] && [ -f "$HERE/answers/task-scanner.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m14/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"
for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing any earlier $CLUSTER cluster"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

echo "setup: copying the files of the lab into labs/m14/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK"
cp "$HERE"/starter/*.yaml "$WORK"/

echo "setup: creating cluster $CLUSTER (1 node), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
EOK

echo "setup: creating the namespace m14-lab and making it the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m14-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m14-lab >/dev/null
kubectl --context "kind-$CLUSTER" wait --for=condition=Ready node --all --timeout=120s >/dev/null

echo "setup: pulling busybox:1.37.0 into the node"
docker exec "$CLUSTER-control-plane" crictl pull docker.io/library/busybox:1.37.0 >/dev/null 2>&1 ||
  echo "setup: warning: the node could not pull the image now; the first Pod will pull it" >&2

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
K="kubectl --context kind-$CLUSTER"
check "the node is Ready" "$K get nodes --no-headers | grep -q ' Ready '"
check "the node runs Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "the namespace m14-lab exists" "$K get namespace m14-lab"
check "your context uses the namespace m14-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m14-lab ]"
check "the files of the lab are in labs/m14/work" "[ -f \"$WORK/identity.yaml\" ] && [ -f \"$WORK/caps.yaml\" ] && [ -f \"$WORK/readonly.yaml\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi
echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m14-lab."
