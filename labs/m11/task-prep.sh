#!/usr/bin/env bash
# labs/m11/task-prep.sh: prepare the closing timed task of the m11 lab.
# Removes the namespace m11-task if an earlier try left it, then creates it with the ResourceQuota task-quota.
# Safe to run again.
set -euo pipefail
CLUSTER=ckad-m11
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/answers/task-report.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m11/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m11 cluster; run bash labs/m11/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
kubectl --context "$CTX" delete namespace m11-task --ignore-not-found --wait=true --timeout=120s >/dev/null
rm -f "$HERE/work/qos.txt"
kubectl --context "$CTX" create namespace m11-task >/dev/null
kubectl --context "$CTX" -n m11-task create quota task-quota \
  --hard=pods=5,requests.cpu=500m,requests.memory=512Mi,limits.cpu=1,limits.memory=1Gi >/dev/null
echo "task-prep: ready. Start your timer now."
