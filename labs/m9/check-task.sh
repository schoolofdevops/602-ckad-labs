#!/usr/bin/env bash
# labs/m9/check-task.sh: score the closing timed task of the m9 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m9
K="kubectl --context $CTX"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
D=team-webapp

# Requirement 1: the objects exist in m9-task with the prefix.
$K -n m9-task get deployment "$D" >/dev/null 2>&1 && ok "deployment $D exists in m9-task" || no "deployment $D exists in m9-task"
$K -n m9-task get service "$D" >/dev/null 2>&1 && ok "service $D exists in m9-task" || no "service $D exists in m9-task"

# Requirement 2: the label on both objects.
for kind in deployment service; do
  v=$($K -n m9-task get "$kind" "$D" -o jsonpath='{.metadata.labels.tier}' 2>/dev/null)
  [ "$v" = "web" ] && ok "$kind $D has the label tier=web" || no "$kind $D has the label tier=web (found: ${v:-no label})"
done

# Requirement 3: replicas and the patch.
$K -n m9-task rollout status deployment/"$D" --timeout=90s >/dev/null 2>&1
rep=$($K -n m9-task get deployment "$D" -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
[ "$rep" = "2" ] && ok "deployment $D has 2 ready replicas" || no "deployment $D has 2 ready replicas (found: ${rep:-none})"
ll=$($K -n m9-task get deployment "$D" -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="LOG_LEVEL")].value}' 2>/dev/null)
[ "$ll" = "debug" ] && ok "the container has the variable LOG_LEVEL=debug" || no "the container has the variable LOG_LEVEL=debug (found: ${ll:-not set})"

# Right answer in the wrong place scores nothing.
other=""
for ns in default m9-lab m9-dev; do
  $K -n "$ns" get deployment 2>/dev/null | grep -q webapp && other="$other $ns"
done
[ -z "$other" ] && ok "no webapp objects in another namespace" || no "no webapp objects in another namespace (found in:$other)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
