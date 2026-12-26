#!/usr/bin/env bash
# labs/m9/task-prep.sh: prepare the closing timed task of the m9 lab.
# Creates the namespace m9-task and the folder labs/m9/work/task with a base (a Deployment and a Service called
# webapp). Removes what an earlier try made. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m9
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/task-base/deployment.yaml" ] && [ -f "$HERE/answers/task-kustomization.yaml" ] && [ -f "$HERE/check-task.sh" ] || { echo "task-prep: run this script as a file (bash labs/m9/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m9 cluster; run bash labs/m9/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
kubectl --context "$CTX" delete namespace m9-task --ignore-not-found --wait=true --timeout=120s >/dev/null
kubectl --context "$CTX" create namespace m9-task >/dev/null
rm -rf "${HERE:?}/work/task"
mkdir -p "$HERE/work/task/base"
cp "$HERE"/task-base/*.yaml "$HERE/work/task/base/"
echo "task-prep: ready. The base is in labs/m9/work/task/base. Start your timer now."
