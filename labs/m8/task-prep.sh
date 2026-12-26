#!/usr/bin/env bash
# labs/m8/task-prep.sh: prepare the closing timed task of the m8 lab.
# Creates the namespace m8-task with one release called old-app, and removes the podinfo repository from your
# Helm configuration. Removes what an earlier try made. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m8
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/vote/Chart.yaml" ] && [ -f "$HERE/answers/ms-values.yaml" ] && [ -f "$HERE/check-task.sh" ] || { echo "task-prep: run this script as a file (bash labs/m8/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m8 cluster; run bash labs/m8/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
helm repo remove podinfo >/dev/null 2>&1 || true
kubectl --context "$CTX" delete namespace m8-task --ignore-not-found --wait=true --timeout=120s >/dev/null
kubectl --context "$CTX" create namespace m8-task >/dev/null
helm --kube-context "$CTX" install old-app "$HERE/vote" --namespace m8-task >/dev/null
echo "task-prep: ready. Start your timer now."
