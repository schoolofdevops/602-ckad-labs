#!/usr/bin/env bash
# labs/m12/check-task.sh: score the closing timed task of the m12 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails. It never prints a token.
CTX=kind-ckad-m12
K="kubectl --context $CTX"
N="-n m12-task"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
eq() { # eq "<what>" "<found>" "<wanted>"
  if [ "$2" = "$3" ]; then ok "$1"; else no "$1 (found: ${2:-nothing})"; fi
}
jp() { $K $N get "$1" -o "jsonpath=$2" 2>/dev/null; }

# Task 1: the ServiceAccount reporter, with token mounting off.
if $K $N get serviceaccount reporter >/dev/null 2>&1; then
  ok "ServiceAccount reporter exists in m12-task"
  eq "reporter: automountServiceAccountToken is false" "$(jp serviceaccount/reporter '{.automountServiceAccountToken}')" false
else
  no "ServiceAccount reporter exists in m12-task"
fi

# Task 2: the Deployment reports uses it, and its Pods have no token.
if $K $N get deployment reports >/dev/null 2>&1; then
  ok "Deployment reports exists in m12-task"
  eq "reports: the Pod template uses the ServiceAccount reporter" "$(jp deployment/reports '{.spec.template.spec.serviceAccountName}')" reporter
  $K $N rollout status deployment/reports --timeout=90s >/dev/null 2>&1
  eq "reports: 2 replicas are ready" "$(jp deployment/reports '{.status.readyReplicas}')" 2
  vols=$($K $N get pods -l app=reports -o jsonpath='{range .items[*]}{.spec.serviceAccountName} {.spec.volumes[*].name}{"\n"}{end}' 2>/dev/null)
  case "$vols" in *kube-api-access*) no "reports: no Pod mounts an API token (an old Pod or a Pod with a token still exists)" ;; "") no "reports: Pods found" ;; *) ok "reports: no Pod mounts an API token" ;; esac
  case "$vols" in *default*) no "reports: no Pod still runs as default" ;; *) ok "reports: no Pod still runs as default" ;; esac
else
  no "Deployment reports exists in m12-task"
fi

# Task 3: a token file for reporter that lives 20 minutes.
f="$HERE/work/token.txt"
if [ -s "$f" ]; then
  tok=$(tr -d '[:space:]' < "$f")
  payload=$(printf '%s' "$tok" | cut -d. -f2 | tr '_-' '/+')
  while [ $(( ${#payload} % 4 )) -ne 0 ]; do payload="$payload="; done
  claims=$(printf '%s' "$payload" | { base64 -d 2>/dev/null || base64 -D 2>/dev/null; })
  case "$claims" in *system:serviceaccount:m12-task:reporter*) ok "token.txt holds a token for the ServiceAccount reporter" ;; *) no "token.txt holds a token for the ServiceAccount reporter" ;; esac
  exp=$(printf '%s' "$claims" | sed -n 's/.*"exp":\([0-9]*\).*/\1/p')
  iat=$(printf '%s' "$claims" | sed -n 's/.*"iat":\([0-9]*\).*/\1/p')
  if [ -n "$exp" ] && [ -n "$iat" ]; then eq "token.txt: the token lives 20 minutes (1200 seconds)" "$((exp - iat))" 1200; else no "token.txt: the token lives 20 minutes (no exp or iat claim found)"; fi
else
  no "labs/m12/work/token.txt exists and is not empty"
fi

# Right answer in the wrong place scores nothing.
stray=$($K -n m12-lab get serviceaccount reporter -o name 2>/dev/null)
[ -z "$stray" ] && ok "no stray ServiceAccount reporter in m12-lab" || no "no stray ServiceAccount reporter in m12-lab"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
