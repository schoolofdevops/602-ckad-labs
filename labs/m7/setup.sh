#!/usr/bin/env bash
# labs/m7/setup.sh: create or reset the m7 practice cluster and the working folder of the blue/green and canary lab.
#
# One kind node with the node image the hub pins. It writes the manifests the lab supplies into labs/m7/work/
# (rebuilt on every run) and makes the namespace m7-lab. The cluster pulls schoolofdevops/vote:v1 and :v2 and
# busybox itself, the first time a Pod uses them. It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m7
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/setup.sh" ] && [ -f "$HERE/check-task.sh" ] && [ -f "$HERE/answers/task-canary.yaml" ] || { echo "setup: run this script as a file (bash labs/m7/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

echo "setup: making your working folder labs/m7/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK"

# Supplied: the blue Deployment (version v1 of the sample application), 4 replicas.
cat > "$WORK/vote-blue.yaml" <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: vote-blue
spec:
  replicas: 4
  selector:
    matchLabels:
      app: vote
      version: blue
  template:
    metadata:
      labels:
        app: vote
        version: blue
    spec:
      containers:
      - name: vote
        image: schoolofdevops/vote:v1
        ports:
        - containerPort: 80
        readinessProbe:
          httpGet:
            path: /
            port: 80
          periodSeconds: 2
EOF

# Supplied: the green Deployment (version v2), 4 replicas. Only the name, the version label and the image differ.
cat > "$WORK/vote-green.yaml" <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: vote-green
spec:
  replicas: 4
  selector:
    matchLabels:
      app: vote
      version: green
  template:
    metadata:
      labels:
        app: vote
        version: green
    spec:
      containers:
      - name: vote
        image: schoolofdevops/vote:v2
        ports:
        - containerPort: 80
        readinessProbe:
          httpGet:
            path: /
            port: 80
          periodSeconds: 2
EOF

# Supplied: the Service. It starts by selecting the blue Pods only.
cat > "$WORK/vote-svc.yaml" <<'EOF'
apiVersion: v1
kind: Service
metadata:
  name: vote
spec:
  selector:
    app: vote
    version: blue
  ports:
  - port: 80
    targetPort: 80
EOF

echo "setup: creating cluster $CLUSTER (1 node), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
EOK

echo "setup: creating the namespace m7-lab and making it the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m7-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m7-lab >/dev/null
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
check "the namespace m7-lab exists" "$K get namespace m7-lab"
check "your context uses the namespace m7-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m7-lab ]"
check "the supplied manifests are in labs/m7/work" "[ -f \"$WORK/vote-blue.yaml\" ] && [ -f \"$WORK/vote-green.yaml\" ] && [ -f \"$WORK/vote-svc.yaml\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m7-lab."
