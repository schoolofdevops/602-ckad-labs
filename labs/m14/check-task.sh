#!/usr/bin/env bash
# labs/m14/check-task.sh: score the closing timed task of the m14 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m14
K="kubectl --context $CTX"
N="-n m14-task"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
eq() { # eq "<what>" "<found>" "<wanted>"
  if [ "$2" = "$3" ]; then ok "$1"; else no "$1 (found: ${2:-nothing})"; fi
}
jp() { $K $N get deployment/scanner -o "jsonpath=$1" 2>/dev/null; }
T='{.spec.template.spec'

if $K $N get deployment scanner >/dev/null 2>&1; then
  ok "Deployment scanner exists in m14-task"
  eq "scanner: the container is named scanner" "$(jp "$T.containers[0].name}")" scanner
  eq "scanner: the image is unchanged" "$(jp "$T.containers[0].image}")" busybox:1.37.0
  eq "scanner: 2 replicas are asked for" "$(jp '{.spec.replicas}')" 2
  # The user may be set on the Pod or on the container: accept either place.
  u="$(jp "$T.securityContext.runAsUser}")$(jp "$T.containers[0].securityContext.runAsUser}")"
  eq "scanner: the template runs as user 10001" "$u" 10001
  eq "scanner: the container drops ALL capabilities" "$(jp "$T.containers[0].securityContext.capabilities.drop}")" '["ALL"]'
  eq "scanner: the container adds only NET_BIND_SERVICE" "$(jp "$T.containers[0].securityContext.capabilities.add}")" '["NET_BIND_SERVICE"]'
  eq "scanner: the root filesystem is read-only" "$(jp "$T.containers[0].securityContext.readOnlyRootFilesystem}")" true
  $K $N rollout status deployment/scanner --timeout=90s >/dev/null 2>&1
  eq "scanner: 2 replicas are ready" "$(jp '{.status.readyReplicas}')" 2
  eq "scanner: the container runs as uid 10001 (id -u)" "$($K $N exec deploy/scanner -- id -u 2>/dev/null)" 10001
  eq "scanner: the container runs as gid 10001 (id -g)" "$($K $N exec deploy/scanner -- id -g 2>/dev/null)" 10001
else
  no "Deployment scanner exists in m14-task"
fi

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m14-lab; do
  $K -n "$ns" get deployment scanner >/dev/null 2>&1 && stray="$stray $ns"
done
[ -z "$stray" ] && ok "no stray scanner Deployment in another namespace" || no "no stray scanner Deployment in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
