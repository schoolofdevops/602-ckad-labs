#!/usr/bin/env bash
# labs/m20/check-task.sh: score the closing timed task of the m20 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m20
K="kubectl --context $CTX"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$HERE/work"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }

# Task 0: the shell settings, written from memory into one file.
f="$WORK/shell-setup.sh"
if [ -f "$f" ]; then
  grep -Eq "^[[:space:]]*alias[[:space:]]+k=['\"]?kubectl['\"]?" "$f" && ok "the file shell-setup.sh sets the alias k" || no "the file shell-setup.sh sets the alias k"
  grep -q "kubectl completion" "$f" && grep -q "complete .*__start_kubectl k\|compdef k=kubectl" "$f" && ok "the file shell-setup.sh loads completion and connects it to k" || no "the file shell-setup.sh loads completion (kubectl completion) and connects it to k"
  grep -q "expandtab" "$f" && grep -Eq "(tabstop|ts)=2" "$f" && grep -Eq "(shiftwidth|sw)=2" "$f" && ok "the file shell-setup.sh sets expandtab, tabstop=2 and shiftwidth=2" || no "the file shell-setup.sh sets expandtab, tabstop=2 and shiftwidth=2"
else
  no "the file labs/m20/work/shell-setup.sh exists (it holds the alias, the completion and the vim settings)"
fi

# Task 1: the Pod that uses the most CPU in m20-task.
want=$($K -n m20-task get pods -l app=batch -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
got=$(cat "$WORK/task-cpu.txt" 2>/dev/null | tr -d "[:space:]")
[ -n "$want" ] && [ "$got" = "$want" ] && ok "task-cpu.txt holds the name of the Pod that uses the most CPU" || no "task-cpu.txt holds only the name of the Pod that uses the most CPU (found: ${got:-no such file or empty})"

# Task 2: the log of the last run of flaky.
grep -q "the queue url is empty" "$WORK/task-flaky.txt" 2>/dev/null && ok "task-flaky.txt holds the log of the Pod flaky" || no "task-flaky.txt holds the log of the Pod flaky (the line with 'the queue url is empty')"

# Task 3: billing runs, with the right image and the Secret.
$K -n m20-task rollout status deployment/billing --timeout=60s >/dev/null 2>&1
rep=$($K -n m20-task get deployment billing -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
[ "$rep" = "1" ] && ok "Deployment billing has 1 ready replica" || no "Deployment billing has 1 ready replica (found: ${rep:-none})"
img=$($K -n m20-task get deployment billing -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null)
[ "$img" = "nginx:1.27-alpine" ] && ok "Deployment billing uses the image nginx:1.27-alpine" || no "Deployment billing uses the image nginx:1.27-alpine (found: ${img:-none})"
$K -n m20-task get secret billing-token -o jsonpath='{.data.token}' 2>/dev/null | grep -q . && ok "Secret billing-token has the key token" || no "Secret billing-token in m20-task has the key token"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
