#!/usr/bin/env bash
# labs/m19/check-task.sh: score the closing timed task of the m19 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m19
K="kubectl --context $CTX -n m19-task"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
j() { $K get deployment "$1" -o jsonpath="$2" 2>/dev/null; }
eq() { # eq "<what>" "<deployment>" "<jsonpath>" "<expected>"
  v=$(j "$2" "$3")
  [ "$v" = "$4" ] && ok "$1" || no "$1 (found: ${v:-none}, wanted: $4)"
}
C='{.spec.template.spec.containers[0]'

# Task 1: Deployment api
eq "api: readiness probe is an HTTP check on path /"   api "$C.readinessProbe.httpGet.path}" "/"
eq "api: readiness probe uses port 80"                 api "$C.readinessProbe.httpGet.port}" "80"
eq "api: readiness initialDelaySeconds is 5"           api "$C.readinessProbe.initialDelaySeconds}" "5"
eq "api: readiness periodSeconds is 10"                api "$C.readinessProbe.periodSeconds}" "10"
eq "api: liveness probe is an HTTP check on path /"    api "$C.livenessProbe.httpGet.path}" "/"
eq "api: liveness probe uses port 80"                  api "$C.livenessProbe.httpGet.port}" "80"
eq "api: liveness initialDelaySeconds is 15"           api "$C.livenessProbe.initialDelaySeconds}" "15"
eq "api: liveness periodSeconds is 20"                 api "$C.livenessProbe.periodSeconds}" "20"
eq "api: liveness failureThreshold is 2"               api "$C.livenessProbe.failureThreshold}" "2"
eq "api: the image is still nginx:1.29"                api "$C.image}" "nginx:1.29"
eq "api: still 2 replicas"                             api "{.spec.replicas}" "2"

# Task 2: Deployment cache
eq "cache: liveness probe is a TCP check on port 6379" cache "$C.livenessProbe.tcpSocket.port}" "6379"
eq "cache: liveness initialDelaySeconds is 10"         cache "$C.livenessProbe.initialDelaySeconds}" "10"
eq "cache: liveness periodSeconds is 5"                cache "$C.livenessProbe.periodSeconds}" "5"
eq "cache: the image is still redis:7"                 cache "$C.image}" "redis:7"

# The new Pods must come up and be ready (give a fix made a moment ago time to roll out).
$K rollout status deployment/api --timeout=60s >/dev/null 2>&1
$K rollout status deployment/cache --timeout=60s >/dev/null 2>&1
eq "api: 2 ready Pods" api "{.status.readyReplicas}" "2"
eq "cache: 1 ready Pod" cache "{.status.readyReplicas}" "1"

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m19-lab; do
  kubectl --context "$CTX" -n "$ns" get deployment api >/dev/null 2>&1 && stray="$stray $ns"
done
[ -z "$stray" ] && ok "no stray Deployment api in another namespace" || no "no stray Deployment api in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
