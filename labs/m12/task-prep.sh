#!/usr/bin/env bash
# labs/m12/task-prep.sh: prepare the closing timed task of the m12 lab.
# Removes the namespace m12-task if an earlier try left it, then creates it with a Deployment named reports
# (2 replicas of nginx, running as the default ServiceAccount). Safe to run again.
set -euo pipefail
CLUSTER=ckad-m12
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/answers/task-reporter.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m12/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m12 cluster; run bash labs/m12/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
kubectl --context "$CTX" delete namespace m12-task --ignore-not-found --wait=true --timeout=120s >/dev/null
rm -f "$HERE/work/token.txt"
kubectl --context "$CTX" create namespace m12-task >/dev/null
kubectl --context "$CTX" -n m12-task create deployment reports --image=nginx:1.29-alpine --replicas=2 >/dev/null
kubectl --context "$CTX" -n m12-task rollout status deployment/reports --timeout=120s >/dev/null
echo "task-prep: ready. Start your timer now."
