#!/usr/bin/env bash
# labs/m20/task-prep.sh: prepare the closing timed task of the m20 lab.
# Builds the namespace m20-task with: Deployment batch (1 pod, a busy loop limited to 300m CPU), Deployment idle (1 quiet pod),
# Pod flaky (prints one line and stops with exit code 2, so it restarts again and again) and Deployment billing (an image tag
# with a typo, and an environment variable that reads a Secret that does not exist yet). It removes the files that an earlier try
# wrote into labs/m20/work. It waits until flaky has restarted twice and until the metrics of batch are served.
# Safe to run again: it rebuilds the namespace.
set -euo pipefail
CTX=kind-ckad-m20
K="kubectl --context $CTX"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/apps.yaml" ] && [ -f "$HERE/answers/shell-setup.sh" ] && [ -f "$HERE/check-task.sh" ] || { echo "task-prep: run this script as a file (bash labs/m20/task-prep.sh), from your labs clone" >&2; exit 1; }
$K get namespace m20-lab >/dev/null 2>&1 || { echo "task-prep: no m20 cluster; run bash labs/m20/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
WORK="$HERE/work"
mkdir -p "$WORK"
rm -f "$WORK"/task-*.txt "$WORK"/shell-setup.sh

echo "task-prep: preparing the task"
$K delete namespace m20-task --ignore-not-found --wait=true --timeout=120s >/dev/null
$K create namespace m20-task >/dev/null
$K -n m20-task apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: batch
  labels:
    app: batch
spec:
  replicas: 1
  selector:
    matchLabels:
      app: batch
  template:
    metadata:
      labels:
        app: batch
    spec:
      containers:
      - name: batch
        image: busybox:1.36
        command: ["sh", "-c", "while true; do :; done"]
        resources:
          requests:
            cpu: 100m
          limits:
            cpu: 300m
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: idle
  labels:
    app: idle
spec:
  replicas: 1
  selector:
    matchLabels:
      app: idle
  template:
    metadata:
      labels:
        app: idle
    spec:
      containers:
      - name: idle
        image: busybox:1.36
        command: ["sleep", "86400"]
---
apiVersion: v1
kind: Pod
metadata:
  name: flaky
  labels:
    app: flaky
spec:
  containers:
  - name: flaky
    image: busybox:1.36
    command: ["sh", "-c", "echo 'flaky: fatal: the queue url is empty'; exit 2"]
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: billing
  labels:
    app: billing
spec:
  replicas: 1
  selector:
    matchLabels:
      app: billing
  template:
    metadata:
      labels:
        app: billing
    spec:
      containers:
      - name: billing
        image: nginx:1.27-alpne
        env:
        - name: BILLING_TOKEN
          valueFrom:
            secretKeyRef:
              name: billing-token
              key: token
YAML
$K -n m20-task rollout status deployment/batch --timeout=120s >/dev/null
$K -n m20-task rollout status deployment/idle --timeout=120s >/dev/null

echo "task-prep: waiting until flaky has restarted twice (up to 2 minutes)"
for _ in $(seq 1 24); do
  n=$($K -n m20-task get pod flaky -o jsonpath='{.status.containerStatuses[0].restartCount}' 2>/dev/null || true)
  [ "${n:-0}" -ge 2 ] 2>/dev/null && break
  sleep 5
done
echo "task-prep: waiting until the metrics of batch are served (up to 3 minutes)"
for _ in $(seq 1 36); do
  [ -n "$($K -n m20-task top pods -l app=batch --no-headers 2>/dev/null)" ] && break
  sleep 5
done
echo "task-prep: ready. Start your timer now."
