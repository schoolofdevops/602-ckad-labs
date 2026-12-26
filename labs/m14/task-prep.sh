#!/usr/bin/env bash
# labs/m14/task-prep.sh: prepare the closing timed task of the m14 lab.
# Removes the namespace m14-task if an earlier try left it, then creates it with the Deployment scanner, which
# runs as root with the default capabilities. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m14
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/answers/task-scanner.yaml" ] && [ -f "$HERE/starter/caps.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m14/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m14 cluster; run bash labs/m14/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
kubectl --context "$CTX" delete namespace m14-task --ignore-not-found --wait=true --timeout=120s >/dev/null
rm -f "$HERE/work/scanner.yaml"
kubectl --context "$CTX" create namespace m14-task >/dev/null
kubectl --context "$CTX" -n m14-task apply -f - >/dev/null <<'EOT'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: scanner
spec:
  replicas: 2
  selector:
    matchLabels:
      app: scanner
  template:
    metadata:
      labels:
        app: scanner
    spec:
      containers:
      - name: scanner
        image: busybox:1.37.0
        command: ["sleep", "3600"]
EOT
kubectl --context "$CTX" -n m14-task rollout status deployment/scanner --timeout=90s >/dev/null
echo "task-prep: ready. Start your timer now."
