#!/usr/bin/env bash
# labs/m15/check-task.sh: score the closing timed task of the m15 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m15
K="kubectl --context $CTX"
N="-n m15-task"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
eq() { # eq "<what>" "<found>" "<wanted>"
  if [ "$2" = "$3" ]; then ok "$1"; else no "$1 (found: ${2:-nothing})"; fi
}
ij() { $K $N get ingress.networking.k8s.io web -o "jsonpath=$1" 2>/dev/null; }
bj() { $K $N get backups.stable.example.com nightly -o "jsonpath=$1" 2>/dev/null; }

if $K $N get ingress.networking.k8s.io web >/dev/null 2>&1; then
  ok "Ingress web exists in m15-task (networking.k8s.io/v1)"
  eq "web: the host is web.example.com" "$(ij '{.spec.rules[0].host}')" web.example.com
  eq "web: the path is /" "$(ij '{.spec.rules[0].http.paths[0].path}')" /
  eq "web: the pathType is Prefix" "$(ij '{.spec.rules[0].http.paths[0].pathType}')" Prefix
  eq "web: the backend Service is web" "$(ij '{.spec.rules[0].http.paths[0].backend.service.name}')" web
  eq "web: the backend port is 80" "$(ij '{.spec.rules[0].http.paths[0].backend.service.port.number}')" 80
else
  no "Ingress web exists in m15-task (networking.k8s.io/v1)"
fi

if $K $N get backups.stable.example.com nightly >/dev/null 2>&1; then
  ok "Backup nightly exists in m15-task"
  eq "nightly: the schedule is 15 4 * * *" "$(bj '{.spec.schedule}')" "15 4 * * *"
  eq "nightly: keep is 7" "$(bj '{.spec.keep}')" 7
else
  no "Backup nightly exists in m15-task"
fi

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m15-lab; do
  $K -n "$ns" get ingress.networking.k8s.io web >/dev/null 2>&1 && stray="$stray ingress/$ns"
  $K -n "$ns" get backups.stable.example.com nightly >/dev/null 2>&1 && stray="$stray backup/$ns"
done
[ -z "$stray" ] && ok "no stray web or nightly object in another namespace" || no "no stray web or nightly object in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
