#!/usr/bin/env bash
# labs/m17/task-prep.sh: prepare the closing timed task of the m17 lab.
# Creates namespace ingress-task with two backends: Service news (port 80) and Service sport (port 8080, which
# sends to the container port 80). Nginx, 1 pod each. It creates no Ingress: the task is to write one.
# Safe to run again.
set -euo pipefail
CTX=kind-ckad-m17
K="kubectl --context $CTX"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/apps.yaml" ] && [ -f "$HERE/break.sh" ] || { echo "task-prep: run this script as a file (bash labs/m17/task-prep.sh), from your labs clone" >&2; exit 1; }
$K get nodes >/dev/null 2>&1 || { echo "task-prep: no m17 cluster; run bash labs/m17/setup.sh first" >&2; exit 1; }
$K get ingressclass contour >/dev/null 2>&1 || { echo "task-prep: IngressClass contour is missing; run bash labs/m17/setup.sh again" >&2; exit 1; }

$K delete namespace ingress-task --ignore-not-found --wait=true --timeout=120s >/dev/null
$K create namespace ingress-task >/dev/null

backend() { # backend <name> <service port>
  local name="$1" port="$2"
  cat <<YAML
apiVersion: v1
kind: ConfigMap
metadata:
  name: ${name}-conf
data:
  default.conf: |
    server {
      listen 80;
      default_type text/plain;
      location / { return 200 "backend=${name} host=\$host path=\$request_uri\n"; }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ${name}
spec:
  replicas: 1
  selector:
    matchLabels:
      app: ${name}
  template:
    metadata:
      labels:
        app: ${name}
    spec:
      containers:
      - name: nginx
        image: nginx:1.29
        ports:
        - containerPort: 80
        readinessProbe:
          httpGet:
            path: /
            port: 80
        volumeMounts:
        - name: conf
          mountPath: /etc/nginx/conf.d/default.conf
          subPath: default.conf
      volumes:
      - name: conf
        configMap:
          name: ${name}-conf
---
apiVersion: v1
kind: Service
metadata:
  name: ${name}
spec:
  selector:
    app: ${name}
  ports:
  - port: ${port}
    targetPort: 80
---
YAML
}
{ backend news 80; backend sport 8080; } | $K -n ingress-task apply -f - >/dev/null
$K -n ingress-task rollout status deployment/news --timeout=120s >/dev/null
$K -n ingress-task rollout status deployment/sport --timeout=120s >/dev/null
echo "task-prep: ready. Start your timer now."
