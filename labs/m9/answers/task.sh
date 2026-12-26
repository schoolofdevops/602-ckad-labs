#!/usr/bin/env bash
# Working answer of the timed task in the m9 lab. Run it only after you tried the task yourself.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
T="$HERE/../work/task"
mkdir -p "$T/overlay"
cp "$HERE/task-kustomization.yaml" "$T/overlay/kustomization.yaml"
cp "$HERE/task-log-patch.yaml" "$T/overlay/log-patch.yaml"
kubectl kustomize "$T/overlay"
kubectl --context kind-ckad-m9 apply -k "$T/overlay"
