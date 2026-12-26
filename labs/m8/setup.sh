#!/usr/bin/env bash
# labs/m8/setup.sh: create or reset the m8 practice cluster and the working folder of the Helm lab.
#
# One kind node with the node image the hub pins. It makes the namespace m8-lab the default of your context,
# empties the folder labs/m8/work (your working copy), removes the two chart repositories the lab adds
# (metrics-server and podinfo) from your Helm configuration so step 1 starts clean, and installs one broken
# release called stale in the namespace m8-broken for step 4 to find. Other repositories you added are not touched.
# It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail

CLUSTER=ckad-m8
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script empties the folder work/ next to it.
[ -f "$HERE/vote/Chart.yaml" ] && [ -f "$HERE/answers/ms-values.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m8/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"

for tool in docker kind kubectl helm; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }
case "$(helm version --short)" in
  v4.*) ;;
  *) echo "setup: this lab was written for Helm 4 (helm version --short shows $(helm version --short)); some flags and output differ in Helm 3" >&2 ;;
esac

echo "setup: removing what an earlier run of this lab left behind"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true
helm repo remove metrics-server podinfo >/dev/null 2>&1 || true
rm -rf "${WORK:?}"
mkdir -p "$WORK"

echo "setup: creating cluster $CLUSTER (1 node), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
EOK

echo "setup: creating the namespace m8-lab and making it the default of your context"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl --context "kind-$CLUSTER" create namespace m8-lab >/dev/null
kubectl config set-context "kind-$CLUSTER" --namespace m8-lab >/dev/null
kubectl --context "kind-$CLUSTER" wait --for=condition=Ready node --all --timeout=120s >/dev/null

echo "setup: installing the broken release stale in the namespace m8-broken (it names an image tag that does not exist, so it fails after 30 seconds)"
helm --kube-context "kind-$CLUSTER" install stale "$HERE/vote" --namespace m8-broken --create-namespace \
  --set image.tag=v99-missing --wait --timeout 30s >/dev/null 2>&1 || true

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
K="kubectl --context kind-$CLUSTER"
check "the node is Ready" "$K get nodes --no-headers | grep -q ' Ready '"
check "the node runs Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "your context uses the namespace m8-lab" "[ \"\$(kubectl config view --minify --context kind-$CLUSTER -o jsonpath='{..namespace}')\" = m8-lab ]"
check "helm is version 4" "helm version --short | grep -q '^v4\\.'"
check "the local chart passes helm lint" "helm lint \"$HERE/vote\""
check "the release stale exists and has failed" "helm --kube-context kind-$CLUSTER list -A --failed -q | grep -qx stale"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi

echo "setup: done. Cluster $CLUSTER is ready; current context is kind-$CLUSTER, namespace m8-lab."
