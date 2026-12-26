#!/usr/bin/env bash
# labs/m1/task-prep.sh: prepare the closing timed task of the m1 lab.
# Creates namespace m1-task and one Pod, status-page, that never starts. Safe to run again.
set -euo pipefail
CTX=kind-ckad-m1
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m1 cluster; run bash labs/m1/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
kubectl --context "$CTX" delete namespace m1-task --ignore-not-found --wait=true >/dev/null
kubectl --context "$CTX" create namespace m1-task >/dev/null
kubectl --context "$CTX" -n m1-task apply -f - >/dev/null <<'EOT'
apiVersion: v1
kind: Pod
metadata:
  name: status-page
  labels:
    app: status-page
spec:
  containers:
  - name: web
    image: ngnix:1.27
    ports:
    - containerPort: 80
EOT
# Wait until the Pod has reached the state the task starts from, so the first look shows it.
echo "task-prep: preparing the task, this takes up to a minute"
for _ in $(seq 1 60); do
  reason=$(kubectl --context "$CTX" -n m1-task get pod status-page -o jsonpath='{.status.containerStatuses[0].state.waiting.reason}' 2>/dev/null || true)
  case "$reason" in ErrImagePull|ImagePullBackOff) break ;; esac
  sleep 1
done
echo "task-prep: ready. Start your timer now."
