#!/usr/bin/env bash
# labs/m6/task-prep.sh: prepare the closing timed task of the m6 lab.
# Creates the namespace m6-task and the Deployment shop with three revisions: v1, v2, and a bad tag that is stuck.
# Removes what an earlier try made. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m6
CTX=kind-$CLUSTER
K="kubectl --context $CTX -n m6-task"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/setup.sh" ] && [ -f "$HERE/answers/vote-recreate.yaml" ] || { echo "task-prep: run this script as a file (bash labs/m6/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m6 cluster; run bash labs/m6/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task, this takes about a minute"
kubectl --context "$CTX" delete namespace m6-task --ignore-not-found --wait=true --timeout=120s >/dev/null
kubectl --context "$CTX" create namespace m6-task >/dev/null
$K apply -f - >/dev/null <<'EOM'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop
spec:
  replicas: 4
  selector:
    matchLabels:
      app: shop
  template:
    metadata:
      labels:
        app: shop
    spec:
      containers:
      - name: web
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
EOM
$K rollout status deployment/shop --timeout=180s >/dev/null
$K set image deployment/shop web=schoolofdevops/vote:v2 >/dev/null
$K rollout status deployment/shop --timeout=180s >/dev/null
$K set image deployment/shop web=schoolofdevops/vote:v99 >/dev/null
echo "task-prep: ready. Start your timer now."
