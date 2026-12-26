#!/usr/bin/env bash
# labs/m18/setup.sh: create or reset the m18 practice cluster and the working folder of the NetworkPolicy lab.
#
# Two kind nodes (one control plane, one worker) with the node image the hub pins and kind's default network plugin.
# It makes one namespace for each step of the lab, because policies add up: a policy left from one step would change the next.
# Each namespace holds a Deployment and a Service named redis (the destination, image redis:7-alpine) and busybox
# pods that act as clients. It plants one policy, redis-guard in np-read, for the step that reads a policy.
# It writes the files the lab supplies into labs/m18/work/ (rebuilt on every run).
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m18
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/setup.sh" ] && [ -f "$HERE/answers/redis-allow-vote.yaml" ] || { echo "setup: run this script as a file (bash labs/m18/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

echo "setup: making your working folder labs/m18/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK"

# Supplied: the default deny of step 5 (the "Default deny all egress traffic" example of the Kubernetes documentation).
cat > "$WORK/default-deny-egress.yaml" <<'EOM'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-egress
spec:
  podSelector: {}
  policyTypes:
  - Egress
EOM
# Supplied: a colleague's draft for the optional section on direction. It has a mistake: you find it.
cat > "$WORK/vote-wrong.yaml" <<'EOM'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: vote-out
spec:
  podSelector:
    matchLabels:
      app: vote
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: redis
    ports:
    - protocol: TCP
      port: 6379
EOM

echo "setup: creating cluster $CLUSTER (2 nodes), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
- role: worker
EOK

echo "setup: pulling the images onto the nodes"
pids=()
for n in "$CLUSTER-control-plane" "$CLUSTER-worker"; do
  ( for img in docker.io/library/redis:7-alpine docker.io/library/busybox:1.36; do
      docker exec "$n" crictl pull "$img" >/dev/null 2>&1 || echo "setup: warning: could not pre-pull $img on $n (the lab still works; the first start is slower)" >&2
    done ) &
  pids+=($!)
done
for p in "${pids[@]}"; do wait "$p" || true; done

CTX="kind-$CLUSTER"
K="kubectl --context $CTX"
kubectl config use-context "$CTX" >/dev/null
$K wait --for=condition=Ready node --all --timeout=120s >/dev/null

redis() { # redis <namespace> <name>: a Deployment and a Service, label app=<name>
  cat <<YAML | $K -n "$1" apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $2
spec:
  replicas: 1
  selector:
    matchLabels:
      app: $2
  template:
    metadata:
      labels:
        app: $2
    spec:
      containers:
      - name: redis
        image: redis:7-alpine
        ports:
        - containerPort: 6379
        readinessProbe:
          tcpSocket:
            port: 6379
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: $2
spec:
  selector:
    app: $2
  ports:
  - port: 6379
    targetPort: 6379
YAML
}
client() { # client <namespace> <pod name> <labels>: a busybox pod that sleeps, to test from
  $K -n "$1" run "$2" --image=busybox:1.36 --labels="$3" --command -- sleep 86400 >/dev/null
}

echo "setup: creating the namespaces and the applications"
for ns in np-open np-other np-redis np-multi np-ops np-read np-egress np-ip np-dir; do $K create namespace "$ns" >/dev/null; done
for ns in np-open np-redis np-multi np-read np-egress np-ip; do redis "$ns" redis; done
redis np-dir redis
redis np-dir audit
client np-open client app=client
client np-other client app=client
client np-redis vote app=vote
client np-redis other app=other
client np-multi vote app=vote
client np-multi other app=other
client np-ops vote app=vote
client np-ops other app=other
client np-read cart app=cart
client np-read web app=web,tier=frontend
client np-egress vote app=vote
client np-ip a app=a
client np-ip b app=b
client np-dir vote app=vote

echo "setup: planting the policy redis-guard in np-read"
$K -n np-read apply -f - >/dev/null <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: redis-guard
spec:
  podSelector:
    matchLabels:
      app: redis
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          tier: frontend
    ports:
    - protocol: TCP
      port: 6379
YAML

echo "setup: waiting for every pod to be Ready"
for ns in np-open np-other np-redis np-multi np-ops np-read np-egress np-ip np-dir; do
  $K -n "$ns" wait --for=condition=Ready pod --all --timeout=180s >/dev/null
done
$K config set-context "$CTX" --namespace np-open >/dev/null 2>&1 || kubectl config set-context "$CTX" --namespace np-open >/dev/null

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
check "both nodes are Ready" "[ \"\$($K get nodes --no-headers | grep -c ' Ready')\" = 2 ]"
check "the nodes run Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "redis answers in np-open" "$K -n np-open exec client -- sh -c 'echo PING | nc -w 2 redis 6379' | grep -q PONG"
check "your context uses the namespace np-open" "[ \"\$(kubectl config view --minify --context $CTX -o jsonpath='{..namespace}')\" = np-open ]"
check "the supplied files are in labs/m18/work" "[ -f \"$WORK/default-deny-egress.yaml\" ] && [ -f \"$WORK/vote-wrong.yaml\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi
echo "setup: done. Cluster $CLUSTER is ready; current context is $CTX, namespace np-open."
