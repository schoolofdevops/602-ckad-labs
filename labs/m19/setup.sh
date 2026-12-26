#!/usr/bin/env bash
# labs/m19/setup.sh: create or reset the m19 practice cluster (probes and health checks).
#
# One kind node with the node image the hub pins. The script pulls the images the lab uses onto the node, makes the
# namespace m19-lab (the default of your context), empties the folder labs/m19/work (your working copy), and starts
# the starting application: Deployment web (nginx, 2 pods, no probes) and a Service web in front of it.
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m19
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script empties the folder work/ next to it.
[ -f "$HERE/answers/probes-solution.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m19/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true
rm -rf "${WORK:?}"
mkdir -p "$WORK"

echo "setup: creating cluster $CLUSTER (1 node), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
EOK

echo "setup: pulling nginx:1.29, busybox:1.36 and redis:7 onto the node"
for img in docker.io/library/nginx:1.29 docker.io/library/busybox:1.36 docker.io/library/redis:7; do
  docker exec "$CLUSTER-control-plane" crictl pull "$img" >/dev/null 2>&1 || echo "setup: warning: could not pre-pull $img (the lab still works; the first start is slower)" >&2
done

echo "setup: creating the namespace m19-lab and making it the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" wait --for=condition=Ready node --all --timeout=120s >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m19-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m19-lab >/dev/null

echo "setup: starting web (2 pods, no probes) and its Service"
kubectl --context "kind-$CLUSTER" -n m19-lab apply -f - >/dev/null <<'EOT'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
spec:
  replicas: 2
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      containers:
      - name: web
        image: nginx:1.29
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: web
spec:
  selector:
    app: web
  ports:
  - port: 80
    targetPort: 80
EOT
kubectl --context "kind-$CLUSTER" -n m19-lab rollout status deployment/web --timeout=120s >/dev/null

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
K="kubectl --context kind-$CLUSTER"
check "the node is Ready" "$K get nodes --no-headers | grep -q ' Ready '"
check "the node runs Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "the namespace m19-lab exists" "$K get namespace m19-lab"
check "your context uses the namespace m19-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m19-lab ]"
check "web runs two ready pods" "[ \"\$($K -n m19-lab get deployment web -o jsonpath='{.status.readyReplicas}')\" = 2 ]"
check "web has no probe yet" "[ -z \"\$($K -n m19-lab get deployment web -o jsonpath='{.spec.template.spec.containers[0].readinessProbe}')\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m19-lab."
