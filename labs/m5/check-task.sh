#!/usr/bin/env bash
# labs/m5/check-task.sh: score the closing timed task of the m5 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m5
K="kubectl --context $CTX"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
jp() { $K "$@" 2>/dev/null; }

# Requirement 1: the PersistentVolume.
cap=$(jp get pv task-pv -o jsonpath='{.spec.capacity.storage}')
[ "$cap" = "200Mi" ] && ok "PV task-pv has capacity 200Mi" || no "PV task-pv has capacity 200Mi (found: ${cap:-no such PV})"
mode=$(jp get pv task-pv -o jsonpath='{.spec.accessModes[0]}')
[ "$mode" = "ReadWriteOnce" ] && ok "PV task-pv has access mode ReadWriteOnce" || no "PV task-pv has access mode ReadWriteOnce (found: ${mode:-none})"
cls=$(jp get pv task-pv -o jsonpath='{.spec.storageClassName}')
[ "$cls" = "task-sc" ] && ok "PV task-pv has storageClassName task-sc" || no "PV task-pv has storageClassName task-sc (found: ${cls:-none})"
hp=$(jp get pv task-pv -o jsonpath='{.spec.hostPath.path}')
[ "$hp" = "/mnt/ckad-task" ] && ok "PV task-pv uses the hostPath /mnt/ckad-task" || no "PV task-pv uses the hostPath /mnt/ckad-task (found: ${hp:-none})"

# Requirement 2: the claim, in the namespace m5-task, bound to that volume.
req=$(jp -n m5-task get pvc task-pvc -o jsonpath='{.spec.resources.requests.storage}')
[ "$req" = "100Mi" ] && ok "claim task-pvc in m5-task asks for 100Mi" || no "claim task-pvc in m5-task asks for 100Mi (found: ${req:-no such claim})"
ccls=$(jp -n m5-task get pvc task-pvc -o jsonpath='{.spec.storageClassName}')
[ "$ccls" = "task-sc" ] && ok "claim task-pvc has storageClassName task-sc" || no "claim task-pvc has storageClassName task-sc (found: ${ccls:-none})"
vol=$(jp -n m5-task get pvc task-pvc -o jsonpath='{.spec.volumeName}')
phase=$(jp -n m5-task get pvc task-pvc -o jsonpath='{.status.phase}')
[ "$phase" = "Bound" ] && [ "$vol" = "task-pv" ] && ok "claim task-pvc is Bound to task-pv" || no "claim task-pvc is Bound to task-pv (phase: ${phase:-none}, volume: ${vol:-none})"

# Requirement 3: the Pod runs, uses the claim, and wrote the file.
$K -n m5-task wait --for=condition=Ready pod/task-pod --timeout=45s >/dev/null 2>&1
pp=$(jp -n m5-task get pod task-pod -o jsonpath='{.status.phase}')
[ "$pp" = "Running" ] && ok "Pod task-pod is Running in m5-task" || no "Pod task-pod is Running in m5-task (phase: ${pp:-missing})"
img=$(jp -n m5-task get pod task-pod -o jsonpath='{.spec.containers[0].image}')
[ "$img" = "busybox:1.37.0" ] && ok "Pod task-pod uses the image busybox:1.37.0" || no "Pod task-pod uses the image busybox:1.37.0 (found: ${img:-none})"
claim=$(jp -n m5-task get pod task-pod -o jsonpath='{.spec.volumes[*].persistentVolumeClaim.claimName}')
case "$claim" in *task-pvc*) ok "Pod task-pod uses the claim task-pvc" ;; *) no "Pod task-pod uses the claim task-pvc (found: ${claim:-none})" ;; esac
mnt=$(jp -n m5-task get pod task-pod -o jsonpath='{.spec.containers[0].volumeMounts[*].mountPath}')
case " $mnt " in *" /var/task "*) ok "the claim is mounted at /var/task" ;; *) no "the claim is mounted at /var/task (found: ${mnt:-none})" ;; esac
out=$($K -n m5-task exec task-pod -- cat /var/task/result.txt 2>/dev/null)
[ "$out" = "done" ] && ok "/var/task/result.txt holds the line done" || no "/var/task/result.txt holds the line done (found: ${out:-nothing})"

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m5-lab; do
  $K -n "$ns" get pvc task-pvc >/dev/null 2>&1 && stray="$stray $ns"
done
[ -z "$stray" ] && ok "no stray task-pvc in another namespace" || no "no stray task-pvc in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
