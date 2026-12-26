#!/usr/bin/env bash
# labs/m13/task-prep.sh: prepare the closing timed task of the m13 lab.
# Removes the namespace m13-task if an earlier try left it, then creates it with the ServiceAccounts ci-runner and
# auditor, and removes the answer file of an earlier try. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m13
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ "$(basename "$HERE")" = m13 ] && [ -f "$HERE/answers/task-solution.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m13/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m13 cluster; run bash labs/m13/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
kubectl --context "$CTX" delete namespace m13-task --ignore-not-found --wait=true --timeout=120s >/dev/null
rm -f "$HERE/work/answer.txt"
kubectl --context "$CTX" create namespace m13-task >/dev/null
kubectl --context "$CTX" -n m13-task create serviceaccount ci-runner >/dev/null
kubectl --context "$CTX" -n m13-task create serviceaccount auditor >/dev/null
echo "task-prep: ready. Start your timer now."
