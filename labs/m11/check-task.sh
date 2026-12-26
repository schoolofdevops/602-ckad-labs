#!/usr/bin/env bash
# labs/m11/check-task.sh: score the closing timed task of the m11 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m11
K="kubectl --context $CTX"
N="-n m11-task"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
eq() { # eq "<what>" "<found>" "<wanted>"
  if [ "$2" = "$3" ]; then ok "$1"; else no "$1 (found: ${2:-nothing})"; fi
}
jp() { $K $N get "$1" -o "jsonpath=$2" 2>/dev/null; }

# Task 1: the Pod report.
if $K $N get pod report >/dev/null 2>&1; then
  ok "Pod report exists in m11-task"
  eq "report: image is nginx:1.29-alpine" "$(jp pod/report '{.spec.containers[0].image}')" nginx:1.29-alpine
  eq "report: requests are cpu 100m, memory 64Mi" "$(jp pod/report '{.spec.containers[0].resources.requests.cpu} {.spec.containers[0].resources.requests.memory}')" "100m 64Mi"
  eq "report: limits are cpu 200m, memory 128Mi" "$(jp pod/report '{.spec.containers[0].resources.limits.cpu} {.spec.containers[0].resources.limits.memory}')" "200m 128Mi"
else
  no "Pod report exists in m11-task"
fi

# Task 2: the Deployment worker.
if $K $N get deployment worker >/dev/null 2>&1; then
  ok "Deployment worker exists in m11-task"
  eq "worker: image is nginx:1.29-alpine" "$(jp deployment/worker '{.spec.template.spec.containers[0].image}')" nginx:1.29-alpine
  eq "worker: requests are cpu 100m, memory 64Mi" "$(jp deployment/worker '{.spec.template.spec.containers[0].resources.requests.cpu} {.spec.template.spec.containers[0].resources.requests.memory}')" "100m 64Mi"
  eq "worker: limits are cpu 200m, memory 128Mi" "$(jp deployment/worker '{.spec.template.spec.containers[0].resources.limits.cpu} {.spec.template.spec.containers[0].resources.limits.memory}')" "200m 128Mi"
  $K $N rollout status deployment/worker --timeout=60s >/dev/null 2>&1
  eq "worker: 3 replicas are ready" "$(jp deployment/worker '{.status.readyReplicas}')" 3
else
  no "Deployment worker exists in m11-task"
fi

# Task 3: the file with the QoS class, and a quota that was left alone.
eq "labs/m11/work/qos.txt holds the QoS class of report" "$(tr -d '[:space:]' < "$HERE/work/qos.txt" 2>/dev/null)" Burstable
eq "quota task-quota is unchanged" "$(jp resourcequota/task-quota '{.spec.hard.pods} {.spec.hard.requests\.cpu} {.spec.hard.requests\.memory} {.spec.hard.limits\.cpu} {.spec.hard.limits\.memory}')" "5 500m 512Mi 1 1Gi"
eq "the quota counts the four Pods (requests.cpu used)" "$(jp resourcequota/task-quota '{.status.used.requests\.cpu}')" 400m

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m11-lab; do
  for o in pod/report deployment/worker; do
    $K -n "$ns" get "$o" >/dev/null 2>&1 && stray="$stray $o@$ns"
  done
done
[ -z "$stray" ] && ok "no stray report or worker in another namespace" || no "no stray report or worker in another namespace (found:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
