#!/usr/bin/env bash
# labs/m17/check-task.sh: score the closing timed task of the m17 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails. The last two requirements fetch through
# the Ingress from your machine, so a half fix cannot pass.
CTX=kind-ckad-m17
K="kubectl --context $CTX -n ingress-task"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }

$K get ingress portal >/dev/null 2>&1 && ok "Ingress portal exists in namespace ingress-task" || no "Ingress portal exists in namespace ingress-task (kubectl get ingress -n ingress-task)"

cls=$($K get ingress portal -o jsonpath='{.spec.ingressClassName}' 2>/dev/null)
host=$($K get ingress portal -o jsonpath='{.spec.rules[*].host}' 2>/dev/null)
[ "$cls" = "contour" ] && [ -n "$host" ] && [ "$(echo "$host" | tr ' ' '\n' | sort -u)" = "portal.example.test" ] \
  && ok "Ingress portal has class contour and host portal.example.test" \
  || no "Ingress portal has class contour and host portal.example.test (found class: ${cls:-none}, host: ${host:-none})"

paths=$($K get ingress portal -o jsonpath='{range .spec.rules[*].http.paths[*]}{.path} {.pathType} {.backend.service.name}:{.backend.service.port.number}{"\n"}{end}' 2>/dev/null)
echo "$paths" | command grep -Eq '^/news Prefix news:80$' \
  && ok "path /news (Prefix) points at Service news on port 80" \
  || no "path /news (Prefix) points at Service news on port 80 (read it with kubectl get ingress portal -n ingress-task -o yaml)"
echo "$paths" | command grep -Eq '^/sport Prefix sport:8080$' \
  && ok "path /sport (Prefix) points at Service sport on port 8080" \
  || no "path /sport (Prefix) points at Service sport on port 8080 (read it with kubectl get ingress portal -n ingress-task -o yaml)"

fetch() {
  local p="$1" out=""
  for _ in 1 2 3 4 5 6; do
    out=$(curl -s --max-time 3 -H "Host: portal.example.test" "http://localhost:8081$p" 2>/dev/null)
    echo "$out" | command grep -q "backend=${p#/} " && return 0
    sleep 5
  done
  return 1
}
fetch /news && ok "a request to /news with Host portal.example.test is answered by news" \
  || no "a request to /news with Host portal.example.test is answered by news (try: curl -i -H 'Host: portal.example.test' http://localhost:8081/news)"
fetch /sport && ok "a request to /sport with Host portal.example.test is answered by sport" \
  || no "a request to /sport with Host portal.example.test is answered by sport (try: curl -i -H 'Host: portal.example.test' http://localhost:8081/sport)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
