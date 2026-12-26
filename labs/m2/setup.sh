#!/usr/bin/env bash
# labs/m2/setup.sh: create or reset the m2 practice cluster and the working copy of the sample app.
#
# One kind node with the node image the hub pins. It pulls the two base images the lab builds from and the
# registry image of an optional section, so no build waits on a download. It copies the sample app into
# labs/m2/work/ (your working copy, rebuilt on every run) and removes what an earlier run of this lab left in
# Docker: the containers ckad-m2-run and ckad-m2-registry, and the images this lab builds.
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m2
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/vote/Dockerfile" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m2/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"
# Names this lab makes in Docker. Nothing else is touched.
CONTAINERS=(ckad-m2-run ckad-m2-registry)
IMAGES=(ckad-vote:1.0 ckad-vote:2.0 ckad-task:1.0 ckad-task:2.0 ckad-hello:single ckad-hello:multi ckad-site:1.0 localhost:5001/ckad-vote:2.0)
BASE_IMAGES=(python:3.12-alpine python:3.13-alpine registry:2)

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true
for c in "${CONTAINERS[@]}"; do docker rm -f -v "$c" >/dev/null 2>&1 || true; done
for i in "${IMAGES[@]}"; do docker rmi -f "$i" >/dev/null 2>&1 || true; done
rm -f /tmp/ckad-vote-2.0.tar /tmp/ckad-task-1.0.tar /tmp/ckad-task-2.0.tar

echo "setup: pulling the base images (python 3.12 and 3.13 on alpine, and the registry image)"
for i in "${BASE_IMAGES[@]}"; do
  docker image inspect "$i" >/dev/null 2>&1 || docker pull -q "$i" >/dev/null
done

echo "setup: making your working copy in labs/m2/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK"
cp -R "$HERE/vote" "$WORK/vote"
cp -R "$HERE/multistage" "$WORK/multistage"
mkdir -p "$WORK/site"
cp "$HERE/site/index.html" "$WORK/site/index.html"

echo "setup: creating cluster $CLUSTER (1 node), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
EOK

echo "setup: creating the namespace m2-lab and making it the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m2-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m2-lab >/dev/null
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
check "the namespace m2-lab exists" "$K get namespace m2-lab"
check "your context uses the namespace m2-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m2-lab ]"
check "the base images are on this machine" "docker image inspect python:3.12-alpine python:3.13-alpine registry:2"
check "the working copy of the sample app has its Dockerfile" "[ -f \"$WORK/vote/Dockerfile\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi
# A warning, not a check: the lab publishes a container on this port.
if (exec 3<>/dev/tcp/127.0.0.1/18080) 2>/dev/null; then
  echo "setup: warning: something already listens on port 18080; step 2 of the lab needs it free" >&2
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m2-lab."
