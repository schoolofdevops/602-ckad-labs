#!/usr/bin/env bash
# labs/m7/task-prep.sh: prepare the closing timed task of the m7 lab.
# Creates the namespace m7-task, the Deployment shop (8 Pods of version v1) and the Service shop in it.
# Removes what an earlier try made. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m7
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/setup.sh" ] && [ -f "$HERE/check-task.sh" ] && [ -f "$HERE/answers/task-canary.yaml" ] || { echo "task-prep: run this script as a file (bash labs/m7/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m7 cluster; run bash labs/m7/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
kubectl --context "$CTX" delete namespace m7-task --ignore-not-found --wait=true --timeout=120s >/dev/null
kubectl --context "$CTX" create namespace m7-task >/dev/null
kubectl --context "$CTX" -n m7-task apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop
spec:
  replicas: 8
  selector:
    matchLabels:
      app: shop
      track: stable
  template:
    metadata:
      labels:
        app: shop
        track: stable
    spec:
      containers:
      - name: shop
        image: schoolofdevops/vote:v1
        ports:
        - containerPort: 80
        readinessProbe:
          httpGet:
            path: /
            port: 80
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: shop
spec:
  selector:
    app: shop
  ports:
  - port: 80
    targetPort: 80
EOF
kubectl --context "$CTX" -n m7-task wait --for=condition=Available deployment/shop --timeout=180s >/dev/null
echo "task-prep: ready. Start your timer now."
