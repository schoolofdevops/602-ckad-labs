#!/usr/bin/env bash
# labs/m8/check-task.sh: score the closing timed task of the m8 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m8
H="helm --kube-context $CTX"
K="kubectl --context $CTX"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }

# Requirement 1: the repository.
url=$(helm repo list 2>/dev/null | awk '$1=="podinfo"{print $2}')
case "$url" in https://stefanprodan.github.io/podinfo*) ok "repository podinfo is added" ;; *) no "repository podinfo is added with the URL https://stefanprodan.github.io/podinfo (found: ${url:-no such repository})" ;; esac

# Requirement 2: the release task-app in m8-task, from the chart podinfo 7.1.0, upgraded once.
meta=$($H -n m8-task get metadata task-app 2>/dev/null)
field() { echo "$meta" | awk -v k="$1:" '$1==k{print $2}'; }
st=$(field STATUS)
[ "$st" = "deployed" ] && ok "release task-app in m8-task has the status deployed" || no "release task-app in m8-task has the status deployed (found: ${st:-no such release})"
cv="$(field CHART)-$(field VERSION)"
[ "$cv" = "podinfo-7.1.0" ] && ok "release task-app uses the chart podinfo-7.1.0" || no "release task-app uses the chart podinfo-7.1.0 (found: ${cv#-})"
rev=$(field REVISION)
[ "${rev:-0}" -ge 2 ] 2>/dev/null && ok "release task-app has been upgraded (revision 2 or higher)" || no "release task-app has been upgraded at least once (found revision: ${rev:-none})"

# Requirement 3: the values of the upgraded release.
vals=$($H -n m8-task get values task-app 2>/dev/null)
rc=$(echo "$vals" | awk '$1=="replicaCount:"{print $2}')
[ "$rc" = "2" ] && ok "replicaCount is 2 in the release values" || no "replicaCount is 2 in the release values (found: ${rc:-not set})"
msg=$(echo "$vals" | awk '$1=="message:"{print $2}')
[ "$msg" = "upgraded" ] && ok "ui.message is upgraded in the release values" || no "ui.message is upgraded in the release values (found: ${msg:-not set})"

# Requirement 4: the cluster follows the values.
$K -n m8-task rollout status deployment/task-app-podinfo --timeout=90s >/dev/null 2>&1
rep=$($K -n m8-task get deployment task-app-podinfo -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
[ "$rep" = "2" ] && ok "deployment task-app-podinfo has 2 ready replicas" || no "deployment task-app-podinfo has 2 ready replicas (found: ${rep:-none})"

# Requirement 5: old-app is gone.
if $H -n m8-task list -q 2>/dev/null | grep -qx old-app; then no "release old-app is uninstalled"; else ok "release old-app is uninstalled"; fi

# Right answer in the wrong place scores nothing.
other=""
for ns in default m8-lab; do
  $H -n "$ns" list -q 2>/dev/null | grep -qx task-app && other="$other $ns"
done
[ -z "$other" ] && ok "no stray task-app in another namespace" || no "no stray task-app in another namespace (found in:$other)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
