#!/usr/bin/env bash
# labs/m20/setup.sh: create or reset the m20 practice cluster and the working folder of the debugging lab.
#
# One kind node with the node image the hub pins. It installs metrics-server v0.9.1 (the version the hub pins as
# versions.metrics_server) from its own release manifest, adds the flag --kubelet-insecure-tls (the kubelet of a kind
# node serves a certificate that no CA signed, so metrics-server cannot verify it; never use the flag on a production
# cluster), and waits until kubectl top answers for a pod. It makes the namespace m20-lab the default of your context,
# empties the folder labs/m20/work (your working copy) and starts the applications of labs/m20/apps.yaml: three
# of them are broken on purpose (a crash loop, an image that cannot be pulled, a missing ConfigMap) and one Service
# has the wrong target port. It waits until the crash loop has restarted twice, so Part 1 has a restart count to read.
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m20
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
METRICS_SERVER_VERSION=v0.9.1
METRICS_SERVER_URL="https://github.com/kubernetes-sigs/metrics-server/releases/download/$METRICS_SERVER_VERSION/components.yaml"
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script empties the folder work/ next to it.
[ -f "$HERE/apps.yaml" ] && [ -f "$HERE/answers/shell-setup.sh" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m20/setup.sh), from your labs clone" >&2; exit 1; }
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

echo "setup: pulling busybox:1.36, nginx:1.27-alpine and metrics-server $METRICS_SERVER_VERSION onto the node"
for img in docker.io/library/busybox:1.36 docker.io/library/nginx:1.27-alpine "registry.k8s.io/metrics-server/metrics-server:$METRICS_SERVER_VERSION"; do
  docker exec "$CLUSTER-control-plane" crictl pull "$img" >/dev/null 2>&1 || echo "setup: warning: could not pre-pull $img (the lab still works; the first start is slower)" >&2
done

kubectl config use-context "kind-$CLUSTER" >/dev/null
K="kubectl --context kind-$CLUSTER"
$K wait --for=condition=Ready node --all --timeout=120s >/dev/null

echo "setup: installing metrics-server $METRICS_SERVER_VERSION with --kubelet-insecure-tls (kind only)"
$K apply -f "$METRICS_SERVER_URL" >/dev/null
$K -n kube-system patch deployment metrics-server --type=json \
  -p '[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]' >/dev/null
$K -n kube-system rollout status deployment/metrics-server --timeout=180s >/dev/null

echo "setup: creating the namespace m20-lab and making it the default of your context"
$K create namespace m20-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m20-lab >/dev/null

echo "setup: starting the applications (api, web and report are broken on purpose)"
$K apply -f "$HERE/apps.yaml" >/dev/null
for d in tally burner site; do $K rollout status "deployment/$d" --timeout=180s >/dev/null; done
$K wait --for=condition=Ready pod/worker pod/analytics --timeout=180s >/dev/null

echo "setup: waiting until api has restarted twice (up to 3 minutes), so Part 1 has a restart count to read"
ok=no
for _ in $(seq 1 36); do
  n=$($K get pods -l app=api -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}' 2>/dev/null || true)
  if [ "${n:-0}" -ge 2 ] 2>/dev/null; then ok=yes; break; fi
  sleep 5
done
[ "$ok" = yes ] || echo "setup: warning: api has not restarted twice yet; wait a minute before Part 1" >&2

echo "setup: waiting until kubectl top answers for the pod burner (up to 3 minutes)"
ready=no
for i in $(seq 1 36); do
  if [ -n "$($K top pods -l app=burner --no-headers 2>/dev/null)" ]; then ready=yes; break; fi
  echo "setup: metrics not served yet (try $i of 36)"
  sleep 5
done
[ "$ready" = yes ] || { echo "setup: the metrics API did not serve pod metrics in 3 minutes; run: kubectl -n kube-system logs deploy/metrics-server" >&2; exit 1; }

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
check "the node is Ready and runs Kubernetes v1.37" "$K get nodes --no-headers | grep -q ' Ready .*v1\\.37\\.'"
check "your context uses the namespace m20-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m20-lab ]"
check "kubectl top nodes answers" "$K top nodes"
check "tally runs 2 pods" "[ \"\$($K get deployment tally -o jsonpath='{.status.readyReplicas}')\" = 2 ]"
check "the Service site has the wrong target port" "[ \"\$($K get service site -o jsonpath='{.spec.ports[0].targetPort}')\" = 8080 ]"
check "the ConfigMap report-config does not exist yet" "! $K get configmap report-config"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m20-lab."
