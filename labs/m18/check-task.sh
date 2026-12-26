#!/usr/bin/env bash
# labs/m18/check-task.sh: score the closing timed task of the m18 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails. It sends a real request from each client pod,
# so a policy that is written but selects the wrong pods cannot pass.
CTX=kind-ckad-m18
K="kubectl --context $CTX -n np-task"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
ask() { # ask <pod>: PING the Service ledger from a pod; prints the answer
  $K exec "$1" -- sh -c 'echo PING | timeout 15 nc -w 2 ledger 6379 2>&1' 2>/dev/null
}

$K get networkpolicy ledger-access >/dev/null 2>&1 && ok "NetworkPolicy ledger-access exists in namespace np-task" || no "NetworkPolicy ledger-access exists in namespace np-task (kubectl get networkpolicy -n np-task)"

sel=$($K get networkpolicy ledger-access -o jsonpath='{.spec.podSelector.matchLabels.app}' 2>/dev/null)
[ "$sel" = "ledger" ] && ok "the policy selects the Pods labelled app=ledger" || no "the policy selects the Pods labelled app=ledger (found: ${sel:-no such selector})"

l1=$($K get pod billing -o jsonpath='{.metadata.labels.app}' 2>/dev/null)
l2=$($K get pod audit -o jsonpath='{.metadata.labels.app}' 2>/dev/null)
[ "$l1" = "billing" ] && [ "$l2" = "audit" ] && ok "the labels of the Pods billing and audit are unchanged" || no "the labels of the Pods billing and audit are unchanged (found: ${l1:-none} and ${l2:-none})"

got=""
for _ in 1 2 3 4; do
  got=$(ask billing); case "$got" in *PONG*) break ;; esac
  sleep 3
done
case "$got" in *PONG*) ok "the Pod billing reaches ledger on port 6379" ;; *) no "the Pod billing reaches ledger on port 6379 (no answer: the policy blocks it, or it does not select the right Pods)" ;; esac

got=$(ask audit)
case "$got" in *PONG*) no "the Pod audit is refused (it still got an answer: the policy lets it through)" ;; *) ok "the Pod audit is refused" ;; esac

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
