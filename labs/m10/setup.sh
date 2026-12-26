#!/usr/bin/env bash
# labs/m10/setup.sh: create or reset the m10 practice cluster and the working folder of the ConfigMaps and Secrets lab.
#
# One kind node with the node image the hub pins. It writes the files the lab supplies into labs/m10/work/
# (rebuilt on every run, every Secret value in them is an invented one) and makes the namespace m10-lab.
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m10
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/setup.sh" ] && [ -f "$HERE/answers/vote-2-envfrom-volume.yaml" ] || { echo "setup: run this script as a file (bash labs/m10/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

echo "setup: making your working folder labs/m10/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK/v2"

# Supplied: the Deployment and Service of steps 2 and 3. It has no configuration yet: you add it.
cat > "$WORK/vote.yaml" <<'EOM'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: vote
spec:
  replicas: 1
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
        readinessProbe:
          httpGet:
            path: /
            port: 80
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: vote
spec:
  selector:
    app: vote
  ports:
  - port: 80
    targetPort: 80
EOM

# Supplied: the input files of step 1 and step 3. Every value is invented.
printf 'OPTION_A=Cats\nOPTION_B=Dogs\n' > "$WORK/vote.env"
printf 'theme=dark\nbanner=Vote now\n' > "$WORK/app.properties"
printf 'theme=light\nbanner=Vote now\n' > "$WORK/v2/app.properties"
printf 'not-a-real-key\n' > "$WORK/api-key.txt"

# Supplied: a Pod that needs a pull Secret (step 5). The registry name is reserved for examples and never answers.
cat > "$WORK/private-pod.yaml" <<'EOM'
apiVersion: v1
kind: Pod
metadata:
  name: private-pod
spec:
  containers:
  - name: web
    image: registry.example.com/shop/web:1.0
EOM

# Supplied: the Pods of the optional sections.
cat > "$WORK/subpath-pod.yaml" <<'EOM'
apiVersion: v1
kind: Pod
metadata:
  name: subpath-demo
spec:
  containers:
  - name: demo
    image: busybox:1.37.0
    command: ["sleep", "3600"]
    volumeMounts:
    - name: settings
      mountPath: /etc/whole
    - name: settings
      mountPath: /etc/single.properties
      subPath: app.properties
  volumes:
  - name: settings
    configMap:
      name: vote-file
EOM
cat > "$WORK/items-pod.yaml" <<'EOM'
apiVersion: v1
kind: Pod
metadata:
  name: items-demo
spec:
  containers:
  - name: demo
    image: busybox:1.37.0
    command: ["sleep", "3600"]
    volumeMounts:
    - name: settings
      mountPath: /etc/site
  volumes:
  - name: settings
    configMap:
      name: vote-file
      items:
      - key: app.properties
        path: conf/site.properties
EOM
cat > "$WORK/frozen.yaml" <<'EOM'
apiVersion: v1
kind: ConfigMap
metadata:
  name: frozen
data:
  theme: dark
immutable: true
EOM
cat > "$WORK/frozen-changed.yaml" <<'EOM'
apiVersion: v1
kind: ConfigMap
metadata:
  name: frozen
data:
  theme: light
immutable: true
EOM

echo "setup: creating cluster $CLUSTER (1 node), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
EOK

echo "setup: creating the namespace m10-lab and making it the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m10-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m10-lab >/dev/null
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
check "the namespace m10-lab exists" "$K get namespace m10-lab"
check "your context uses the namespace m10-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m10-lab ]"
check "the supplied files are in labs/m10/work" "[ -f \"$WORK/vote.yaml\" ] && [ -f \"$WORK/vote.env\" ] && [ -f \"$WORK/app.properties\" ] && [ -f \"$WORK/api-key.txt\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m10-lab."
