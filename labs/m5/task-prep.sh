#!/usr/bin/env bash
# labs/m5/task-prep.sh: prepare the closing timed task of the m5 lab.
# Creates the namespace m5-task and the directory /mnt/ckad-task on the node. Removes what an earlier try made.
# Safe to run again.
(return 0 2>/dev/null) && { echo "task-prep: run this with bash (bash labs/m5/task-prep.sh), do not source it" >&2; return 1; }
set -euo pipefail
CLUSTER=ckad-m5
CTX=kind-$CLUSTER
NODE="$CLUSTER-control-plane"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# answers/pv.yaml exists only in labs/m5.
[ -f "$HERE/setup.sh" ] && [ -f "$HERE/answers/pv.yaml" ] || { echo "task-prep: run this script as a file (bash labs/m5/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m5 cluster; run bash labs/m5/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
kubectl --context "$CTX" delete namespace m5-task --ignore-not-found --wait=true >/dev/null
kubectl --context "$CTX" delete pv task-pv --ignore-not-found --wait=true >/dev/null
docker exec "$NODE" rm -rf /mnt/ckad-task
docker exec "$NODE" mkdir -p /mnt/ckad-task
kubectl --context "$CTX" create namespace m5-task >/dev/null
echo "task-prep: ready. Start your timer now."
