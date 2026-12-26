#!/usr/bin/env bash
# labs/m18/task-prep.sh: prepare the closing timed task of the m18 lab.
# Removes the namespace np-task if an earlier try left it, creates it again and puts in it the Deployment ledger
# (Redis, label app=ledger, with a Service of the same name) and two busybox pods: billing (app=billing) and audit
# (app=audit). It creates no NetworkPolicy: the task is to write one. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m18
CTX=kind-$CLUSTER
K="kubectl --context $CTX"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder of this day.
[ -f "$HERE/answers/redis-allow-vote.yaml" ] && [ -f "$HERE/answers/task.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m18/task-prep.sh), from your labs clone" >&2; exit 1; }
$K get nodes >/dev/null 2>&1 || { echo "task-prep: no m18 cluster; run bash labs/m18/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task, this takes up to a minute"
$K delete namespace np-task --ignore-not-found --wait=true --timeout=120s >/dev/null
$K create namespace np-task >/dev/null
$K -n np-task apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ledger
spec:
  replicas: 1
  selector:
    matchLabels:
      app: ledger
  template:
    metadata:
      labels:
        app: ledger
    spec:
      containers:
      - name: redis
        image: redis:7-alpine
        ports:
        - containerPort: 6379
        readinessProbe:
          tcpSocket:
            port: 6379
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: ledger
spec:
  selector:
    app: ledger
  ports:
  - port: 6379
    targetPort: 6379
YAML
$K -n np-task run billing --image=busybox:1.36 --labels=app=billing --command -- sleep 86400 >/dev/null
$K -n np-task run audit --image=busybox:1.36 --labels=app=audit --command -- sleep 86400 >/dev/null
$K -n np-task rollout status deployment/ledger --timeout=120s >/dev/null
$K -n np-task wait --for=condition=Ready pod --all --timeout=120s >/dev/null
echo "task-prep: ready. Start your timer now."
