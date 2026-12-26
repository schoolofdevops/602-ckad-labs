#!/usr/bin/env bash
# labs/m15/setup.sh: create or reset the m15 practice cluster.
#
# One node on kind, with the node image the hub pins. It installs the operator cert-manager v1.21.3 from its release
# manifest, waits until its webhook answers, then seeds one Issuer and one Certificate in the namespace m15-lab and
# waits until the Certificate is Ready. It makes m15-lab the default namespace of your kubectl context and copies the
# files the lab supplies from labs/m15/starter into labs/m15/work (rebuilt on every run). It needs internet access to
# github.com and quay.io. It ends with its own checks and stops with a message if one fails.
#
# Safe to run again: it deletes the cluster first, then builds it fresh.
set -euo pipefail
CLUSTER=ckad-m15
# Node image: tag and digest as pinned in the series hub (versions.kind_node). Do not edit.
NODE_IMAGE='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
# cert-manager version, as pinned in the series hub (versions.cert_manager).
CM_URL='https://github.com/cert-manager/cert-manager/releases/download/v1.21.3/cert-manager.yaml'
# A kind network of its own, so this course does not touch a network you made yourself.
export KIND_EXPERIMENTAL_DOCKER_NETWORK=ckad-kind
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/starter/cronjob-old.yaml" ] && [ -f "$HERE/answers/task-ingress.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "setup: run this script as a file (bash labs/m15/setup.sh), from your labs clone" >&2; exit 1; }
WORK="$HERE/work"
for tool in docker kind kubectl; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is not installed (see the Environment page)" >&2; exit 1; }
done
docker info >/dev/null 2>&1 || { echo "setup: Docker is not running" >&2; exit 1; }

echo "setup: removing any earlier $CLUSTER cluster"
kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true

echo "setup: copying the files of the lab into labs/m15/work"
rm -rf "${WORK:?}"
mkdir -p "$WORK"
cp "$HERE"/starter/*.yaml "$WORK"/

echo "setup: creating cluster $CLUSTER (1 node), this takes a minute or two"
kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s --config - <<'EOK'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
EOK

CTX="kind-$CLUSTER"
K="kubectl --context $CTX"
$K wait --for=condition=Ready node --all --timeout=120s >/dev/null

echo "setup: installing cert-manager v1.21.3, this takes a few minutes the first time"
$K apply -f "$CM_URL" >/dev/null
$K -n cert-manager rollout status deployment/cert-manager --timeout=240s >/dev/null
$K -n cert-manager rollout status deployment/cert-manager-cainjector --timeout=240s >/dev/null
$K -n cert-manager rollout status deployment/cert-manager-webhook --timeout=240s >/dev/null

echo "setup: creating the namespace m15-lab and making it the default of your context"
$K create namespace m15-lab >/dev/null
kubectl config use-context "$CTX" >/dev/null
kubectl config set-context "$CTX" --namespace m15-lab >/dev/null

echo "setup: creating the Issuer demo-issuer and the Certificate demo"
SEED='apiVersion: cert-manager.io/v1
kind: Issuer
metadata:
  name: demo-issuer
spec:
  selfSigned: {}
---
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: demo
spec:
  secretName: demo-tls
  commonName: demo.example.com
  dnsNames:
  - demo.example.com
  issuerRef:
    name: demo-issuer
    kind: Issuer'
# The webhook can refuse for a few seconds after its Deployment is ready: try again.
seeded=0
for _ in $(seq 1 20); do
  if printf '%s\n' "$SEED" | $K -n m15-lab apply -f - >/dev/null 2>&1; then seeded=1; break; fi
  sleep 5
done
[ "$seeded" = 1 ] || { echo "setup: cert-manager did not accept the Issuer and Certificate in 100 seconds" >&2; exit 1; }
$K -n m15-lab wait --for=condition=Ready certificate/demo --timeout=120s >/dev/null

# ---- the script's own checks ----
echo "setup: checking the result"
fails=0
check() { # check "<what>" "<shell command that must succeed>"
  if bash -c "$2" >/dev/null 2>&1; then echo "setup: ok    $1"; else echo "setup: FAILED $1" >&2; fails=1; fi
}
check "the node is Ready" "$K get nodes --no-headers | grep -q ' Ready '"
check "the node runs Kubernetes v1.37" "$K get nodes --no-headers | grep -q 'v1\\.37\\.'"
check "the cert-manager CRDs exist" "$K get crd certificates.cert-manager.io"
check "the Certificate demo is Ready" "$K -n m15-lab get certificate demo --no-headers | grep -q True"
check "the Secret demo-tls exists" "$K -n m15-lab get secret demo-tls"
check "your context uses the namespace m15-lab" "[ \"\$(kubectl config view --minify --context $CTX -o jsonpath='{..namespace}')\" = m15-lab ]"
check "the files of the lab are in labs/m15/work" "[ -f \"$WORK/cronjob-old.yaml\" ] && [ -f \"$WORK/crontab-crd.yaml\" ]"
if [ "$fails" != 0 ]; then
  echo "setup: one or more checks failed. Read the FAILED lines above, then run this script again." >&2
  exit 1
fi
echo "setup: done. Cluster $CLUSTER is ready; current context is $CTX, namespace m15-lab."
