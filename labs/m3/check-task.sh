#!/usr/bin/env bash
# labs/m3/check-task.sh: score the closing timed task of the m3 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m3
K="kubectl --context $CTX"
N="-n m3-task"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
eq() { # eq "<what>" "<found>" "<wanted>"
  if [ "$2" = "$3" ]; then ok "$1"; else no "$1 (found: ${2:-nothing})"; fi
}

# Task 1: the Job backup.
if $K $N get job backup >/dev/null 2>&1; then
  ok "Job backup exists in m3-task"
  eq "backup: completions is 4" "$($K $N get job backup -o jsonpath='{.spec.completions}' 2>/dev/null)" 4
  eq "backup: parallelism is 2" "$($K $N get job backup -o jsonpath='{.spec.parallelism}' 2>/dev/null)" 2
  eq "backup: backoffLimit is 2" "$($K $N get job backup -o jsonpath='{.spec.backoffLimit}' 2>/dev/null)" 2
  eq "backup: activeDeadlineSeconds is 120" "$($K $N get job backup -o jsonpath='{.spec.activeDeadlineSeconds}' 2>/dev/null)" 120
  eq "backup: image is busybox:1.37" "$($K $N get job backup -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null)" busybox:1.37
  $K $N wait --for=condition=complete job/backup --timeout=60s >/dev/null 2>&1
  eq "backup: 4 Pods succeeded" "$($K $N get job backup -o jsonpath='{.status.succeeded}' 2>/dev/null)" 4
else
  no "Job backup exists in m3-task"
fi

# Task 2: the CronJob cleanup and the run started by hand.
if $K $N get cronjob cleanup >/dev/null 2>&1; then
  ok "CronJob cleanup exists in m3-task"
  eq "cleanup: schedule is 30 2 * * *" "$($K $N get cronjob cleanup -o jsonpath='{.spec.schedule}' 2>/dev/null)" "30 2 * * *"
  eq "cleanup: successfulJobsHistoryLimit is 1" "$($K $N get cronjob cleanup -o jsonpath='{.spec.successfulJobsHistoryLimit}' 2>/dev/null)" 1
  eq "cleanup: failedJobsHistoryLimit is 2" "$($K $N get cronjob cleanup -o jsonpath='{.spec.failedJobsHistoryLimit}' 2>/dev/null)" 2
  eq "cleanup: concurrencyPolicy is Replace" "$($K $N get cronjob cleanup -o jsonpath='{.spec.concurrencyPolicy}' 2>/dev/null)" Replace
  eq "cleanup: image is busybox:1.37" "$($K $N get cronjob cleanup -o jsonpath='{.spec.jobTemplate.spec.template.spec.containers[0].image}' 2>/dev/null)" busybox:1.37
else
  no "CronJob cleanup exists in m3-task"
fi
if $K $N get job cleanup-now >/dev/null 2>&1; then
  ok "Job cleanup-now exists in m3-task"
  eq "cleanup-now: it was created from the CronJob cleanup" "$($K $N get job cleanup-now -o jsonpath='{.metadata.ownerReferences[0].name}' 2>/dev/null)" cleanup
else
  no "Job cleanup-now exists in m3-task"
fi

# Right answer in the wrong place scores nothing.
stray=""
for kind in job cronjob; do
  for n in backup cleanup cleanup-now; do
    for ns in default m3-lab; do
      $K -n "$ns" get "$kind" "$n" >/dev/null 2>&1 && stray="$stray $kind/$n@$ns"
    done
  done
done
[ -z "$stray" ] && ok "no stray Job or CronJob in another namespace" || no "no stray Job or CronJob in another namespace (found:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
