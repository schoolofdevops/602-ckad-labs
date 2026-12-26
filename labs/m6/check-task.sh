#!/usr/bin/env bash
# labs/m6/check-task.sh: score the closing timed task of the m6 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m6
K="kubectl --context $CTX"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
jp() { $K "$@" 2>/dev/null; }

# Give a rollout that is still running up to 90 seconds to finish.
$K -n m6-task rollout status deployment/shop --timeout=90s >/dev/null 2>&1

# Requirement 1: the image.
img=$(jp -n m6-task get deployment shop -o jsonpath='{.spec.template.spec.containers[0].image}')
[ "$img" = "schoolofdevops/vote:v4" ] && ok "Deployment shop runs the image schoolofdevops/vote:v4" || no "Deployment shop runs the image schoolofdevops/vote:v4 (found: ${img:-no such Deployment})"

# Requirement 2: the strategy.
st=$(jp -n m6-task get deployment shop -o jsonpath='{.spec.strategy.type}')
[ "$st" = "RollingUpdate" ] && ok "the strategy type is RollingUpdate" || no "the strategy type is RollingUpdate (found: ${st:-none})"
sg=$(jp -n m6-task get deployment shop -o jsonpath='{.spec.strategy.rollingUpdate.maxSurge}')
[ "$sg" = "2" ] && ok "maxSurge is 2" || no "maxSurge is 2 (found: ${sg:-none})"
un=$(jp -n m6-task get deployment shop -o jsonpath='{.spec.strategy.rollingUpdate.maxUnavailable}')
[ "$un" = "0" ] && ok "maxUnavailable is 0" || no "maxUnavailable is 0 (found: ${un:-none})"

# Requirement 3: five replicas, all available, and the rollout finished.
rep=$(jp -n m6-task get deployment shop -o jsonpath='{.spec.replicas}')
av=$(jp -n m6-task get deployment shop -o jsonpath='{.status.availableReplicas}')
[ "$rep" = "5" ] && [ "$av" = "5" ] && ok "5 replicas are wanted and 5 are available" || no "5 replicas are wanted and 5 are available (wanted: ${rep:-none}, available: ${av:-none})"

# Requirement 4: the rollback to revision 2 happened. The ReplicaSet of v2 got a new revision number (4) when it was
# brought back, and the Deployment stands at revision 5 after the update to v4.
rs=$(jp -n m6-task get rs -l app=shop -o jsonpath='{range .items[*]}{.spec.template.spec.containers[0].image} {.metadata.annotations.deployment\.kubernetes\.io/revision}{"\n"}{end}')
case "$rs" in *"schoolofdevops/vote:v2 4"*) ok "revision 2 was rolled back to (its ReplicaSet is now revision 4)" ;; *) no "revision 2 was rolled back to (its ReplicaSet should be revision 4; found: $(echo "$rs" | tr '\n' ';'))" ;; esac
rev=$(jp -n m6-task get deployment shop -o jsonpath='{.metadata.annotations.deployment\.kubernetes\.io/revision}')
[ "$rev" = "5" ] && ok "the Deployment is at revision 5" || no "the Deployment is at revision 5 (found: ${rev:-none})"
bad=$(jp -n m6-task get rs -l app=shop -o jsonpath='{range .items[*]}{.spec.template.spec.containers[0].image} {.spec.replicas}{"\n"}{end}')
case "$bad" in *"v99 0"*) ok "the ReplicaSet of the bad tag v99 holds no Pods" ;; *) no "the ReplicaSet of the bad tag v99 holds no Pods (found: $(echo "$bad" | tr '\n' ';'))" ;; esac

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m6-lab; do
  $K -n "$ns" get deployment shop >/dev/null 2>&1 && stray="$stray $ns"
done
[ -z "$stray" ] && ok "no stray Deployment shop in another namespace" || no "no stray Deployment shop in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
