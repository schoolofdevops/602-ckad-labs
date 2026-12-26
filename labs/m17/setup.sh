#!/usr/bin/env bash
# labs/m17/setup.sh: create or reset the m17 practice cluster.
#
# One control plane node and one worker on kind, with the node image the hub pins. The worker maps host ports
# 8081 and 8444 to its ports 80 and 443 (ports below 1024 need root on many systems and are often taken). It installs
# the Contour ingress controller (version v1.33.8, pinned) and waits for it, creates the IngressClass contour, and
# starts two backends (Services vote and result) and a pod named client in namespace m17-lab. It creates no Ingress:
# you write those. The IngressClass is NOT marked as the default class.
# Contour: https://projectcontour.io/docs/1.33/ (its guide for kind clusters maps the ports on a worker node).
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m17
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
CONTOUR_VERSION=v1.33.8
CONTOUR_URL="https://raw.githubusercontent.com/projectcontour/contour/$CONTOUR_VERSION/examples/render/contour.yaml"
HTTP_PORT=8081
HTTPS_PORT=8444
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder of this day.
[ -f "$HERE/apps.yaml" ] && [ -f "$HERE/break.sh" ] || { echo "setup: run this script as a file (bash labs/m17/setup.sh), from your labs clone" >&2; exit 1; }

for tool in docker kind kubectl curl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing any earlier $CLUSTER cluster"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

# Fail loudly if something else already listens on a host port the lab needs.
for p in "$HTTP_PORT" "$HTTPS_PORT"; do
  if (exec 3<>"/dev/tcp/127.0.0.1/$p") 2>/dev/null; then
    echo "setup: host port $p is already in use. Stop the program that uses it (or delete the kind cluster that maps it), then run this script again." >&2
    exit 1
  fi
done

echo "setup: creating cluster $CLUSTER (2 nodes), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<YAML
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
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

echo "setup: pulling the images onto the nodes"
pull_images() {
  for img in docker.io/library/nginx:1.29 docker.io/library/busybox:1.36 docker.io/envoyproxy/envoy:distroless-v1.38.9 "ghcr.io/projectcontour/contour:$CONTOUR_VERSION"; do
    docker exec "$1" crictl pull "$img" >/dev/null 2>&1 || echo "setup: warning: could not pre-pull $img on $1 (the lab still works; the first start is slower)" >&2
  done
}
pids=()
for n in "$CLUSTER-control-plane" "$CLUSTER-worker"; do pull_images "$n" & pids+=($!); done
for p in "${pids[@]}"; do wait "$p" || true; done

kubectl config use-context "kind-$CLUSTER" >/dev/null
echo "setup: waiting for every node to be Ready"
kubectl wait --for=condition=Ready node --all --timeout=120s >/dev/null

echo "setup: installing Contour $CONTOUR_VERSION from $CONTOUR_URL"
kubectl apply -f "$CONTOUR_URL" >/dev/null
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

echo "setup: creating namespace m17-lab and making it the default of this context"
kubectl create namespace m17-lab >/dev/null
kubectl config set-context --current --namespace m17-lab >/dev/null

echo "setup: starting the backends vote and result, their Services and the client pod"
kubectl apply -f "$HERE/apps.yaml" >/dev/null
kubectl rollout status deployment/vote --timeout=120s >/dev/null
kubectl rollout status deployment/result --timeout=120s >/dev/null
kubectl wait --for=condition=Ready pod/client --timeout=120s >/dev/null

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m17-lab. Ingress listens on http://localhost:$HTTP_PORT and https://localhost:$HTTPS_PORT."
