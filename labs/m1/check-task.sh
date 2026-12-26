#!/usr/bin/env bash
# labs/m1/check-task.sh: score the closing timed task of the m1 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m1
K="kubectl --context $CTX"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }

$K get namespace m1-task >/dev/null 2>&1 && ok "namespace m1-task exists" || no "namespace m1-task exists"

# Give a Pod that was just fixed a moment to start, so a correct answer is not marked down.
$K -n m1-task wait --for=condition=Ready pod/status-page --timeout=30s >/dev/null 2>&1
phase=$($K -n m1-task get pod status-page -o jsonpath='{.status.phase}' 2>/dev/null)
ready=$($K -n m1-task get pod status-page -o jsonpath='{.status.containerStatuses[0].ready}' 2>/dev/null)
[ "$phase" = "Running" ] && [ "$ready" = "true" ] && ok "Pod status-page is Running and Ready in m1-task" || no "Pod status-page is Running and Ready in m1-task (phase: ${phase:-missing}, ready: ${ready:-none})"

img=$($K -n m1-task get pod status-page -o jsonpath='{.spec.containers[0].image}' 2>/dev/null)
[ "$img" = "nginx:1.27" ] && ok "the image is nginx:1.27" || no "the image is nginx:1.27 (found: ${img:-none})"

# Fields the fix must keep.
cname=$($K -n m1-task get pod status-page -o jsonpath='{.spec.containers[0].name}' 2>/dev/null)
label=$($K -n m1-task get pod status-page -o jsonpath='{.metadata.labels.app}' 2>/dev/null)
cport=$($K -n m1-task get pod status-page -o jsonpath='{.spec.containers[0].ports[0].containerPort}' 2>/dev/null)
[ "$cname" = "web" ] && ok "the container is still named web" || no "the container is still named web (found: ${cname:-none})"
[ "$label" = "status-page" ] && ok "the label app=status-page is kept" || no "the label app=status-page is kept (found: ${label:-none})"
[ "$cport" = "80" ] && ok "containerPort 80 is kept" || no "containerPort 80 is kept (found: ${cport:-none})"

svc=$($K -n m1-task get svc -o name 2>/dev/null | wc -l | tr -d ' ')
[ "$svc" = "0" ] && ok "no Service in m1-task (the task did not ask for one)" || no "no Service in m1-task (found $svc)"

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m1-lab m1-other; do
  $K -n "$ns" get pod status-page >/dev/null 2>&1 && stray="$stray $ns"
done
[ -z "$stray" ] && ok "no stray status-page Pod in another namespace" || no "no stray status-page Pod in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
