#!/usr/bin/env bash
# labs/m16/task-prep.sh: prepare the closing timed task of the m16 lab.
# Creates the namespace m16-task with: Deployment catalog (2 pods, no Service), Deployment orders (1 pod) with a
# Service orders that has two faults, and a helper pod probe that check-task.sh uses. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m16
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder.
[ -f "$HERE/answers/task-solution.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m16/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m16 cluster; run bash labs/m16/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task, this takes up to a minute"
kubectl --context "$CTX" delete namespace m16-task --ignore-not-found --wait=true --timeout=120s >/dev/null
kubectl --context "$CTX" create namespace m16-task >/dev/null
kubectl --context "$CTX" -n m16-task apply -f - >/dev/null <<'EOT'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: catalog
spec:
  replicas: 2
  selector:
    matchLabels:
      app: catalog
  template:
    metadata:
      labels:
        app: catalog
    spec:
      containers:
      - name: web
        image: nginx:1.29
        ports:
        - containerPort: 80
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders
spec:
  replicas: 1
  selector:
    matchLabels:
      app: orders
  template:
    metadata:
      labels:
        app: orders
    spec:
      containers:
      - name: web
        image: nginx:1.29
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: orders
spec:
  selector:
    app: order
  ports:
  - port: 80
    targetPort: 81
---
apiVersion: v1
kind: Pod
metadata:
  name: probe
  labels:
    app: probe
spec:
  containers:
  - name: probe
    image: busybox:1.36
    command: ["sleep", "86400"]
EOT
kubectl --context "$CTX" -n m16-task rollout status deployment/catalog --timeout=120s >/dev/null
kubectl --context "$CTX" -n m16-task rollout status deployment/orders --timeout=120s >/dev/null
kubectl --context "$CTX" -n m16-task wait --for=condition=Ready pod/probe --timeout=120s >/dev/null
echo "task-prep: ready. Start your timer now."
