#!/usr/bin/env bash
# labs/m15/task-prep.sh: prepare the closing timed task of the m15 lab.
# Removes the namespace m15-task and the CRD backups.stable.example.com if an earlier try left them, then creates
# the namespace, the CRD and the broken manifest labs/m15/work/ingress-old.yaml. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m15
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$HERE/answers/task-ingress.yaml" ] && [ -f "$HERE/starter/cronjob-old.yaml" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m15/task-prep.sh), from your labs clone" >&2; exit 1; }
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m15 cluster; run bash labs/m15/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task"
kubectl --context "$CTX" delete namespace m15-task --ignore-not-found --wait=true --timeout=120s >/dev/null
kubectl --context "$CTX" delete crd backups.stable.example.com --ignore-not-found --wait=true --timeout=120s >/dev/null
mkdir -p "$HERE/work"
cat > "$HERE/work/ingress-old.yaml" <<'EOT'
apiVersion: extensions/v1beta1
kind: Ingress
metadata:
  name: web
spec:
  rules:
  - host: web.example.com
    http:
      paths:
      - path: /
        backend:
          serviceName: web
          servicePort: 80
EOT
kubectl --context "$CTX" create namespace m15-task >/dev/null
kubectl --context "$CTX" apply -f - >/dev/null <<'EOT'
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  name: backups.stable.example.com
spec:
  group: stable.example.com
  versions:
  - name: v1
    served: true
    storage: true
    schema:
      openAPIV3Schema:
        type: object
        properties:
          spec:
            type: object
            properties:
              schedule:
                type: string
              keep:
                type: integer
  scope: Namespaced
  names:
    plural: backups
    singular: backup
    kind: Backup
EOT
kubectl --context "$CTX" wait --for=condition=Established crd/backups.stable.example.com --timeout=60s >/dev/null
echo "task-prep: ready. Start your timer now."
