#!/usr/bin/env bash
# labs/m2/task-prep.sh: prepare the closing timed task of the m2 lab.
# Writes the folder labs/m2/work/task (a Dockerfile with a wrong CMD and the program it should start), creates the
# namespace m2-task and one Pod, task-web, that asks for the image ckad-task:1.0. Safe to run again.
set -euo pipefail
CLUSTER=ckad-m2
CTX=kind-$CLUSTER
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Stop unless this is the lab folder: the script removes and rebuilds the folder work/ next to it.
[ -f "$HERE/vote/Dockerfile" ] && [ -f "$HERE/setup.sh" ] || { echo "task-prep: run this script as a file (bash labs/m2/task-prep.sh), from your labs clone" >&2; exit 1; }
TASK="$HERE/work/task"
kubectl --context "$CTX" get nodes >/dev/null 2>&1 || { echo "task-prep: no m2 cluster; run bash labs/m2/setup.sh from the top folder of your labs clone first" >&2; exit 1; }
echo "task-prep: preparing the task, this takes up to a minute"
# Start clean: the Pod and its namespace, the images and the files an earlier try made.
kubectl --context "$CTX" delete namespace m2-task --ignore-not-found --wait=true >/dev/null
docker rmi -f ckad-task:1.0 ckad-task:2.0 >/dev/null 2>&1 || true
docker exec "$CLUSTER-control-plane" crictl rmi docker.io/library/ckad-task:1.0 docker.io/library/ckad-task:2.0 >/dev/null 2>&1 || true
rm -f /tmp/ckad-task-1.0.tar /tmp/ckad-task-2.0.tar
rm -rf "${TASK:?}"
mkdir -p "$TASK"
cat > "$TASK/server.py" <<'EOPY'
from http.server import BaseHTTPRequestHandler, HTTPServer

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"task-web is up\n")

HTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
EOPY
cat > "$TASK/Dockerfile" <<'EODF'
FROM python:3.12-alpine
WORKDIR /app
COPY server.py /app/server.py
EXPOSE 8080
CMD ["python", "serve.py"]
EODF
kubectl --context "$CTX" create namespace m2-task >/dev/null
kubectl --context "$CTX" -n m2-task apply -f - >/dev/null <<'EOT'
apiVersion: v1
kind: Pod
metadata:
  name: task-web
  labels:
    app: task-web
spec:
  containers:
  - name: web
    image: ckad-task:1.0
    ports:
    - containerPort: 8080
EOT
# Wait until the Pod has reached the state the task starts from (the image is not in the cluster yet).
for _ in $(seq 1 60); do
  reason=$(kubectl --context "$CTX" -n m2-task get pod task-web -o jsonpath='{.status.containerStatuses[0].state.waiting.reason}' 2>/dev/null || true)
  case "$reason" in ErrImagePull|ImagePullBackOff) break ;; esac
  sleep 1
done
echo "task-prep: ready. Start your timer now."
