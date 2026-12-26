#!/usr/bin/env bash
# labs/m3/task-prep.sh: prepare the closing timed task of the m3 lab.
# Removes the namespace m3-task if an earlier try left it, removes the task's objects if they landed in the wrong
# namespace (default or m3-lab), and creates m3-task empty. Safe to run again.
(return 0 2>/dev/null) && { echo "task-prep: run this with bash (bash labs/m3/task-prep.sh), do not source it" >&2; return 1; }
set -euo pipefail
CLUSTER=ckad-m3
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/broken-job.yaml" ] && [ -f "$HERE/answers/task-cleanup.yaml" ] || { echo "task-prep: run this script as a file (bash labs/m3/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m3 cluster; run bash labs/m3/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
kubectl --context "$CTX" delete namespace m3-task --ignore-not-found --wait=true --timeout=90s >/dev/null
for kind in job cronjob; do
  for n in backup cleanup cleanup-now; do
    for ns in default m3-lab; do kubectl --context "$CTX" -n "$ns" delete "$kind" "$n" --ignore-not-found >/dev/null; done
  done
done
kubectl --context "$CTX" create namespace m3-task >/dev/null
echo "task-prep: ready. Start your timer now."
