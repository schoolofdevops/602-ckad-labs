#!/usr/bin/env bash
# labs/m16/setup.sh: create or reset the m16 practice cluster (Services).
#
# One kind node with the node image the hub pins. The node port 30080 is mapped to 127.0.0.1:30080 on your machine,
# so the NodePort step can be reached from the host. The script pulls the images the lab uses onto the node, makes
# the namespaces m16-lab (the default of your context) and m16-other, empties the folder labs/m16/work (your working
# copy), and starts the app WITHOUT Services: Deployment vote (2 pods) and Deployment redis.
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m16
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script empties the folder work/ next to it.
[ -f "$HERE/answers/task-solution.yaml" ] && [ -f "$HERE/broken.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m16/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true
rm -rf "${WORK:?}"
mkdir -p "$WORK"

if (exec 3<>/dev/tcp/127.0.0.1/30080) 2>/dev/null; then
  echo "setup: port 30080 on this machine is already in use; stop the program that uses it and run this script again" >&2
  exit 1
fi

echo "setup: creating cluster $CLUSTER (1 node, node port 30080 mapped to 127.0.0.1), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
  extraPortMappings:
  - containerPort: 30080
    hostPort: 30080
    listenAddress: "127.0.0.1"
    protocol: TCP
EOK

echo "setup: pulling vote:v1, redis:7, busybox:1.36 and nginx:1.29 onto the node"
for img in docker.io/schoolofdevops/vote:v1 docker.io/library/redis:7 docker.io/library/busybox:1.36 docker.io/library/nginx:1.29; do
  docker exec "$CLUSTER-control-plane" crictl pull "$img" >/dev/null 2>&1 || echo "setup: warning: could not pre-pull $img (the lab still works; the first start is slower)" >&2
done

echo "setup: creating the namespaces m16-lab and m16-other, and making m16-lab the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" wait --for=condition=Ready node --all --timeout=120s >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m16-lab >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m16-other >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m16-lab >/dev/null

echo "setup: starting vote (2 pods) and redis (no Services yet)"
kubectl --context "kind-$CLUSTER" -n m16-lab apply -f - >/dev/null <<'EOT'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: vote
spec:
  replicas: 2
  selector:
    matchLabels:
      app: vote
  template:
    metadata:
      labels:
        app: vote
    spec:
      containers:
      - name: vote
        image: schoolofdevops/vote:v1
        ports:
        - containerPort: 80
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: redis
spec:
  replicas: 1
  selector:
    matchLabels:
      app: redis
  template:
    metadata:
      labels:
        app: redis
    spec:
      containers:
      - name: redis
        image: redis:7
        ports:
        - containerPort: 6379
EOT
kubectl --context "kind-$CLUSTER" -n m16-lab rollout status deployment/vote --timeout=120s >/dev/null
kubectl --context "kind-$CLUSTER" -n m16-lab rollout status deployment/redis --timeout=120s >/dev/null

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
K="kubectl --context kind-$CLUSTER"
check "the node is Ready" "$K get nodes --no-headers | grep -q ' Ready '"
check "the node runs Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "the namespaces m16-lab and m16-other exist" "$K get namespace m16-lab m16-other"
check "your context uses the namespace m16-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m16-lab ]"
check "vote runs two ready pods" "[ \"\$($K -n m16-lab get deployment vote -o jsonpath='{.status.readyReplicas}')\" = 2 ]"
check "no Service exists yet in m16-lab" "[ -z \"\$($K -n m16-lab get service -o name)\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m16-lab."
