#!/usr/bin/env bash
# labs/m1/setup.sh: create or reset the m1 practice cluster.
#
# One control plane node and two workers on kind, with the node image the hub pins.
# It installs sshd in the nodes, so `ssh node01` works from the control plane node the way
# `ssh node01` works from `base` on the exam desktop. It adds two kubeconfig contexts
# (ckad-1, ckad-2) to practise `kubectl config use-context`, and two namespaces.
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m1
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind

for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing any earlier $CLUSTER cluster"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

echo "setup: creating cluster $CLUSTER (3 nodes), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
- role: worker
- role: worker
EOK

CP="$CLUSTER-control-plane"
W1="$CLUSTER-worker"
W2="$CLUSTER-worker2"

echo "setup: installing sshd in the nodes"
install_ssh() {
  docker exec "$1" bash -c '
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq >/dev/null
    apt-get install -y -qq openssh-server openssh-client >/dev/null
    mkdir -p /run/sshd /root/.ssh
    chmod 700 /root/.ssh
    systemctl enable --now ssh >/dev/null 2>&1
  '
}
pids=()
for n in "$CP" "$W1" "$W2"; do install_ssh "$n" & pids+=($!); done
for p in "${pids[@]}"; do wait "$p" || { echo "setup: sshd install failed in a node (no network from the node?)" >&2; exit 1; }; done

echo "setup: giving the control plane node a key and the exam host names"
docker exec "$CP" bash -c '[ -f /root/.ssh/id_ed25519 ] || ssh-keygen -q -t ed25519 -N "" -f /root/.ssh/id_ed25519'
PUB=$(docker exec "$CP" cat /root/.ssh/id_ed25519.pub)
for n in "$W1" "$W2"; do
  docker exec "$n" bash -c "echo '$PUB' >> /root/.ssh/authorized_keys; chmod 600 /root/.ssh/authorized_keys"
done
ip_of() { docker inspect -f '{{ (index .NetworkSettings.Networks "'"$KIND_EXPERIMENTAL_DOCKER_NETWORK"'").IPAddress }}' "$1"; }
docker exec "$CP" bash -c "
  grep -q ' node01\$' /etc/hosts || {
    echo '$(ip_of "$CP") controlplane'
    echo '$(ip_of "$W1") node01'
    echo '$(ip_of "$W2") node02'
  } >> /etc/hosts
  printf 'Host *\n  StrictHostKeyChecking accept-new\n  LogLevel ERROR\n' > /root/.ssh/config
"
# kubectl on the control plane node talks to the cluster as root, like the exam hosts,
# and the k alias is there too, as on the exam hosts.
docker exec "$CP" bash -c 'mkdir -p /root/.kube && cp /etc/kubernetes/admin.conf /root/.kube/config'
docker exec "$CP" bash -c 'grep -q "alias k=" /root/.bashrc || echo "alias k=kubectl" >> /root/.bashrc'

echo "setup: adding two kubeconfig contexts (ckad-1, ckad-2) and the namespaces m1-lab and m1-other"
kubectl config use-context "kind-$CLUSTER" >/dev/null
for c in ckad-1 ckad-2; do kubectl config delete-context "$c" >/dev/null 2>&1 || true; done
kubectl --context "kind-$CLUSTER" create namespace m1-lab >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m1-other >/dev/null
kubectl config set-context ckad-1 --cluster "kind-$CLUSTER" --user "kind-$CLUSTER" >/dev/null
kubectl config set-context ckad-2 --cluster "kind-$CLUSTER" --user "kind-$CLUSTER" --namespace m1-other >/dev/null

echo "setup: waiting for every node to be Ready"
kubectl --context "kind-$CLUSTER" wait --for=condition=Ready node --all --timeout=120s >/dev/null

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
K="kubectl --context kind-$CLUSTER"
check "3 nodes are Ready" "[ \"\$($K get nodes --no-headers | grep -c ' Ready ')\" = 3 ]"
check "nodes run Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "ssh node01 works from the control plane node" "docker exec $CP ssh node01 hostname | grep -qx $W1"
check "contexts ckad-1 and ckad-2 exist" "kubectl config get-contexts -o name | grep -qx ckad-1 && kubectl config get-contexts -o name | grep -qx ckad-2"
check "namespaces m1-lab and m1-other exist" "$K get namespace m1-lab m1-other"
check "the shell settings file is in the clone" "[ -f \"$(cd "$(dirname "$0")" && pwd)/shell-settings.sh\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

kubectl config use-context "kind-$CLUSTER" >/dev/null
echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER."
