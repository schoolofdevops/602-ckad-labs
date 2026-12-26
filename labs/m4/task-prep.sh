#!/usr/bin/env bash
# labs/m4/task-prep.sh: prepare the closing timed task of the m4 lab.
# Recreates the namespace m4-task with one running Pod, report, and puts your kubectl back on the context of the
# lab (kind-ckad-m4, namespace m4-lab), so the task starts the way a new exam task does: you switch first.
# Safe to run again.
set -euo pipefail
CLUSTER=ckad-m4
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder.
[ -f "$HERE/answers/report-solved.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m4/task-prep.sh), from your labs clone" >&2; exit 1; }
K="kubectl --context kind-$CLUSTER"
$K get nodes >/dev/null 2>&1 || { echo "task-prep: no m4 cluster; run bash labs/m4/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task, this takes up to a minute"
$K delete namespace m4-task --ignore-not-found --wait=true --timeout=90s >/dev/null
$K create namespace m4-task >/dev/null
kubectl config delete-context ckad-task >/dev/null 2>&1 || true
kubectl config set-context ckad-task --cluster "kind-$CLUSTER" --user "kind-$CLUSTER" >/dev/null
$K -n m4-task apply -f - >/dev/null <<'EOT'
apiVersion: v1
kind: Pod
metadata:
  name: report
  labels:
    app: report
    tier: web
spec:
  terminationGracePeriodSeconds: 2
  containers:
  - name: app
    image: busybox:1.37.0
    env:
    - name: LOG_LEVEL
      value: info
    command:
    - sh
    - -c
    - |
      while true; do echo "$(date +%T) heartbeat" >> /data/app.log; sleep 3; done &
      exec httpd -f -p 8080 -h /data
    ports:
    - containerPort: 8080
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    emptyDir: {}
EOT
$K -n m4-task wait --for=condition=Ready pod/report --timeout=90s >/dev/null
kubectl config use-context "kind-$CLUSTER" >/dev/null
echo "task-prep: ready. Your kubectl is on the context kind-$CLUSTER. Start your timer now."
