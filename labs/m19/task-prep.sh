#!/usr/bin/env bash
# labs/m19/task-prep.sh: prepare the closing timed task of the m19 lab.
# Creates the namespace m19-task with two Deployments that have no probes: api (nginx, 2 pods) and cache (redis, 1 pod).
# Safe to run again.
set -euo pipefail
CLUSTER=ckad-m19
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder.
[ -f "$HERE/answers/probes-solution.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m19/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m19 cluster; run bash labs/m19/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task, this takes up to a minute"
kubectl --context "$CTX" delete namespace m19-task --ignore-not-found --wait=true --timeout=120s >/dev/null
kubectl --context "$CTX" create namespace m19-task >/dev/null
kubectl --context "$CTX" -n m19-task apply -f - >/dev/null <<'EOT'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
spec:
  replicas: 2
  selector:
    matchLabels:
      app: api
  template:
    metadata:
      labels:
        app: api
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
  name: cache
spec:
  replicas: 1
  selector:
    matchLabels:
      app: cache
  template:
    metadata:
      labels:
        app: cache
    spec:
      containers:
      - name: redis
        image: redis:7
        ports:
        - containerPort: 6379
EOT
kubectl --context "$CTX" -n m19-task rollout status deployment/api --timeout=120s >/dev/null
kubectl --context "$CTX" -n m19-task rollout status deployment/cache --timeout=120s >/dev/null
echo "task-prep: ready. Start your timer now."
