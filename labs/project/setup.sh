#!/usr/bin/env bash
# labs/project/setup.sh: create or reset the practice cluster and the working folder of the project.
#
# Two kind nodes (one control plane, one worker) with the node image the hub pins. The default kind network plugin
# is switched off and Calico (v3.33.1, pinned) is installed in its place, because the project needs a network plugin
# that enforces NetworkPolicy. It installs the Contour ingress controller (v1.33.8, pinned), creates the IngressClass
# contour, makes the namespace vote the default of your context, and starts a pod named client in it. The worker maps
# host ports 8082 and 8445 to its ports 80 and 443 (bound to 127.0.0.1). It writes an empty working folder
# labs/project/work (rebuilt on every run). It deploys none of the application: you build it.
# Both manifests are downloaded to a temporary file and checked against a sha256 recorded here before they are applied.
# Calico: https://docs.tigera.io/calico/3.33/getting-started/kubernetes/kind
# Contour: https://projectcontour.io/docs/1.33/ (its guide for kind clusters maps the ports on a worker node).
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-project
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
CALICO_VERSION=v3.33.1
CALICO_URL="https://raw.githubusercontent.com/projectcalico/calico/$CALICO_VERSION/manifests/calico.yaml"
# sha256 of the manifest published under the tag above (computed from a download on 2026-12-26). A moved tag fails the run.
CALICO_SHA256=3368e62807b949438842e31f46c9b6df741731b4c755d0a622dd062b2cb20495
CONTOUR_VERSION=v1.33.8
CONTOUR_URL="https://raw.githubusercontent.com/projectcontour/contour/$CONTOUR_VERSION/examples/render/contour.yaml"
CONTOUR_SHA256=5738381ac751bf5983c6125f6ee0489b2e2ab2b8bf732c7de409476f3b103696
HTTP_PORT=8082
HTTPS_PORT=8445
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder of the project: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/setup.sh" ] && [ -f "$HERE/answers/vote-deployment-4.yaml" ] || { echo "setup: run this script as a file (bash labs/project/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"

for tool in docker kind kubectl helm curl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
sha256_of() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
# fetch_verified <url> <sha256> <file>: download, compare the checksum, stop on a mismatch.
fetch_verified() {
  curl -fsSL "$1" -o "$3" || { echo "setup: could not download $1" >&2; exit 1; }
  [ "$(sha256_of "$3")" = "$2" ] || { echo "setup: checksum of $1 does not match the one recorded in this script; not applying it" >&2; exit 1; }
}

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

# Fail loudly if something else already listens on a host port the lab needs.
for p in "$HTTP_PORT" "$HTTPS_PORT"; do
  if (exec 3<>"/dev/tcp/127.0.0.1/$p") 2>/dev/null; then
    echo "setup: host port $p is already in use. Stop the program that uses it (or delete the kind cluster that maps it), then run this script again." >&2
    exit 1
  fi
done

echo "setup: making your working folder labs/project/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK"

echo "setup: creating cluster $CLUSTER (2 nodes, no default network plugin), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --config - <<YAML
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
networking:
  disableDefaultCNI: true
  podSubnet: 192.168.0.0/16
nodes:
- role: control-plane
- role: worker
  extraPortMappings:
  - containerPort: 80
    hostPort: $HTTP_PORT
    listenAddress: "127.0.0.1"
  - containerPort: 443
    hostPort: $HTTPS_PORT
    listenAddress: "127.0.0.1"
YAML

CTX="kind-$CLUSTER"
kubectl config use-context "$CTX" >/dev/null

echo "setup: installing Calico $CALICO_VERSION from $CALICO_URL"
fetch_verified "$CALICO_URL" "$CALICO_SHA256" "$TMP/calico.yaml"
kubectl apply -f "$TMP/calico.yaml" >/dev/null
kubectl -n kube-system rollout status daemonset/calico-node --timeout=300s >/dev/null
kubectl -n kube-system rollout status deployment/calico-kube-controllers --timeout=300s >/dev/null
kubectl -n kube-system rollout status deployment/coredns --timeout=300s >/dev/null
echo "setup: waiting for every node to be Ready"
kubectl wait --for=condition=Ready node --all --timeout=180s >/dev/null

echo "setup: pulling the images onto the nodes"
pull_images() {
  for img in docker.io/library/redis:7-alpine docker.io/library/busybox:1.36 docker.io/envoyproxy/envoy:distroless-v1.38.9 "ghcr.io/projectcontour/contour:$CONTOUR_VERSION"; do
    docker exec "$1" crictl pull "$img" >/dev/null 2>&1 || echo "setup: warning: could not pre-pull $img on $1 (the lab still works; the first start is slower)" >&2
  done
}
pids=()
for n in "$CLUSTER-control-plane" "$CLUSTER-worker"; do pull_images "$n" & pids+=($!); done
for p in "${pids[@]}"; do wait "$p" || true; done

echo "setup: installing Contour $CONTOUR_VERSION from $CONTOUR_URL"
fetch_verified "$CONTOUR_URL" "$CONTOUR_SHA256" "$TMP/contour.yaml"
kubectl apply -f "$TMP/contour.yaml" >/dev/null
kubectl -n projectcontour wait --for=condition=complete "job/contour-certgen-${CONTOUR_VERSION//./-}" --timeout=180s >/dev/null
kubectl -n projectcontour rollout status deployment/contour --timeout=180s >/dev/null
kubectl -n projectcontour rollout status daemonset/envoy --timeout=180s >/dev/null

echo "setup: creating IngressClass contour (Contour does not ship one; it matches on the class name)"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: networking.k8s.io/v1
kind: IngressClass
metadata:
  name: contour
spec:
  controller: projectcontour.io/contour
YAML

echo "setup: creating the namespace vote and making it the default of your context"
kubectl create namespace vote >/dev/null
kubectl config set-context "$CTX" --namespace vote >/dev/null

echo "setup: starting the pod client (busybox) in namespace vote"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: client
  namespace: vote
  labels:
    app: client
spec:
  containers:
  - name: client
    image: busybox:1.36
    command: ["sleep", "86400"]
YAML
kubectl wait --for=condition=Ready pod/client --timeout=120s >/dev/null

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
K="kubectl --context $CTX"
check "both nodes are Ready" "[ \"\$($K get nodes --no-headers | grep -c ' Ready ')\" = 2 ]"
check "the nodes run Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "Calico is running on both nodes" "[ \"\$($K -n kube-system get pods -l k8s-app=calico-node --no-headers | grep -c ' Running ')\" = 2 ]"
check "the IngressClass contour exists" "$K get ingressclass contour"
check "the pod client is Running in namespace vote" "$K -n vote get pod client --no-headers | grep -q ' Running '"
check "your context uses the namespace vote" "[ \"\$(kubectl config view --minify --context $CTX -o jsonpath='{..namespace}')\" = vote ]"
check "the working folder labs/project/work exists" "[ -d \"$WORK\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace vote. Ingress listens on http://localhost:$HTTP_PORT."
