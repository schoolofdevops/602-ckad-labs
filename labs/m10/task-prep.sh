#!/usr/bin/env bash
# labs/m10/task-prep.sh: prepare the closing timed task of the m10 lab.
# Removes the namespace m10-task if an earlier try left it, creates it again and puts the Deployment shop-api in it.
# Safe to run again.
set -euo pipefail
CLUSTER=ckad-m10
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder.
[ -f "$HERE/answers/vote-2-envfrom-volume.yaml" ] && [ -f "$HERE/answers/task.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m10/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m10 cluster; run bash labs/m10/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task, this takes up to a minute"
kubectl --context "$CTX" delete namespace m10-task --ignore-not-found --wait=true --timeout=120s >/dev/null
kubectl --context "$CTX" create namespace m10-task >/dev/null
kubectl --context "$CTX" -n m10-task apply -f - >/dev/null <<'EOT'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop-api
  labels:
    app: shop-api
spec:
  replicas: 2
  selector:
    matchLabels:
      app: shop-api
  template:
    metadata:
      labels:
        app: shop-api
    spec:
      containers:
      - name: api
        image: schoolofdevops/vote:v1
        ports:
        - containerPort: 80
        readinessProbe:
          httpGet:
            path: /
            port: 80
          periodSeconds: 2
        resources:
          requests:
            cpu: 20m
            memory: 32Mi
EOT
kubectl --context "$CTX" -n m10-task rollout status deployment/shop-api --timeout=120s >/dev/null
echo "task-prep: ready. Start your timer now."
