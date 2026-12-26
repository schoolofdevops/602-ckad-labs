#!/usr/bin/env bash
# labs/m2/check-task.sh: score the closing timed task of the m2 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m2
K="kubectl --context $CTX"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }

# Requirement 1: the image ckad-task:1.0 is built, and the file at the stated path holds it.
docker image inspect ckad-task:1.0 >/dev/null 2>&1 && ok "the image ckad-task:1.0 exists" || no "the image ckad-task:1.0 exists"
if [ -s /tmp/ckad-task-1.0.tar ]; then
  ok "the file /tmp/ckad-task-1.0.tar exists"
  names=$( { tar -xOf /tmp/ckad-task-1.0.tar manifest.json; tar -xOf /tmp/ckad-task-1.0.tar index.json; } 2>/dev/null )
  case "$names" in *ckad-task:1.0*) ok "the file holds the image ckad-task:1.0" ;; *) no "the file holds the image ckad-task:1.0 (the tag was not found in the archive)" ;; esac
else
  no "the file /tmp/ckad-task-1.0.tar exists"
  no "the file holds the image ckad-task:1.0 (no file)"
fi

# Requirement 2: the Pod runs. Give a Pod that was just fixed a moment to start, so a correct answer is not marked down.
$K -n m2-task wait --for=condition=Ready pod/task-web --timeout=45s >/dev/null 2>&1
phase=$($K -n m2-task get pod task-web -o jsonpath='{.status.phase}' 2>/dev/null)
ready=$($K -n m2-task get pod task-web -o jsonpath='{.status.containerStatuses[0].ready}' 2>/dev/null)
[ "$phase" = "Running" ] && [ "$ready" = "true" ] && ok "Pod task-web is Running and Ready in m2-task" || no "Pod task-web is Running and Ready in m2-task (phase: ${phase:-missing}, ready: ${ready:-none})"

img=$($K -n m2-task get pod task-web -o jsonpath='{.spec.containers[0].image}' 2>/dev/null)
case "$img" in ckad-task:*|docker.io/library/ckad-task:*) ok "the Pod runs an image built from your folder (found: $img)" ;; *) no "the Pod runs an image named ckad-task (found: ${img:-none})" ;; esac
cname=$($K -n m2-task get pod task-web -o jsonpath='{.spec.containers[0].name}' 2>/dev/null)
[ "$cname" = "web" ] && ok "the container is still named web" || no "the container is still named web (found: ${cname:-none})"

# The program must be the one the task gave: the fix is a start command, not a different program.
out=$($K -n m2-task exec task-web -- python -c 'import urllib.request;print(urllib.request.urlopen("http://127.0.0.1:8080").read().decode())' 2>/dev/null)
case "$out" in *"task-web is up"*) ok "the Pod answers on port 8080" ;; *) no "the Pod answers on port 8080 (got: ${out:-nothing})" ;; esac

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m2-lab; do
  $K -n "$ns" get pod task-web >/dev/null 2>&1 && stray="$stray $ns"
done
[ -z "$stray" ] && ok "no stray task-web Pod in another namespace" || no "no stray task-web Pod in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
