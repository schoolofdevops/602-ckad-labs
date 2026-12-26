#!/usr/bin/env bash
# labs/m4/setup.sh: create or reset the m4 practice cluster and the working copy of the starter manifests.
#
# One kind node with the node image the hub pins. It makes two namespaces (m4-lab for the guided parts, m4-task for the
# timed task) and a second kubectl context, ckad-task, that has no default namespace (as a task on the exam
# host starts). It pulls the two small images the lab uses straight into the node, so no Pod waits on a download. It
# copies the starter manifests into labs/m4/work/ (your working copy, rebuilt on every run).
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m4
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/answers/report-solved.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m4/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"
NODE_IMAGES=(docker.io/library/busybox:1.37.0 docker.io/library/nginx:1.27-alpine)

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true
kubectl config delete-context ckad-task >/dev/null 2>&1 || true

echo "setup: making your working copy in labs/m4/work"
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

K="kubectl --context kind-$CLUSTER"
$K wait --for=condition=Ready node --all --timeout=120s >/dev/null

echo "setup: pulling the images of this lab into the node (busybox 1.37.0 and nginx 1.27 on alpine)"
for i in "${NODE_IMAGES[@]}"; do
  docker exec "$CLUSTER-control-plane" crictl pull "$i" >/dev/null
done

echo "setup: creating the namespaces m4-lab and m4-task"
$K create namespace m4-lab >/dev/null
$K create namespace m4-task >/dev/null
echo "setup: making m4-lab the default namespace of your context, and adding the context ckad-task (no default namespace)"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m4-lab >/dev/null
kubectl config set-context ckad-task --cluster "kind-$CLUSTER" --user "kind-$CLUSTER" >/dev/null

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
check "the node is Ready" "$K get nodes --no-headers | grep -q ' Ready '"
check "the node runs Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "the namespaces m4-lab and m4-task exist" "$K get namespace m4-lab m4-task"
check "your context kind-$CLUSTER uses the namespace m4-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m4-lab ]"
check "the context ckad-task exists and has no default namespace" "kubectl config get-contexts ckad-task && [ -z \"\$(kubectl config view --minify --context ckad-task -o jsonpath='{..namespace}')\" ]"
check "the images are in the node" "docker exec $CLUSTER-control-plane crictl images | grep -q busybox && docker exec $CLUSTER-control-plane crictl images | grep -q nginx"
check "the working copy has the starter manifests" "[ -f \"$WORK/web.yaml\" ] && [ -f \"$WORK/broken.yaml\" ] && [ -f \"$WORK/logger.yaml\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m4-lab."
