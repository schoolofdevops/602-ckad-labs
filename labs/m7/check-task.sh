#!/usr/bin/env bash
# labs/m7/check-task.sh: score the closing timed task of the m7 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m7
K="kubectl --context $CTX"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
jp() { $K "$@" 2>/dev/null; }

# Give a Deployment the learner just made time to become Available.
$K -n m7-task wait --for=condition=Available deployment/shop-canary --timeout=60s >/dev/null 2>&1

# Requirement 1: the stable Deployment is scaled down to 4.
rs=$(jp -n m7-task get deployment shop -o jsonpath='{.spec.replicas}')
[ "$rs" = "4" ] && ok "Deployment shop has 4 replicas" || no "Deployment shop has 4 replicas (found: ${rs:-no such Deployment})"
simg=$(jp -n m7-task get deployment shop -o jsonpath='{.spec.template.spec.containers[0].image}')
[ "$simg" = "schoolofdevops/vote:v1" ] && ok "Deployment shop still runs schoolofdevops/vote:v1" || no "Deployment shop still runs schoolofdevops/vote:v1 (found: ${simg:-none})"

# Requirement 2: the canary Deployment.
cr=$(jp -n m7-task get deployment shop-canary -o jsonpath='{.spec.replicas}')
[ "$cr" = "1" ] && ok "Deployment shop-canary has 1 replica" || no "Deployment shop-canary has 1 replica (found: ${cr:-no such Deployment})"
cimg=$(jp -n m7-task get deployment shop-canary -o jsonpath='{.spec.template.spec.containers[0].image}')
[ "$cimg" = "schoolofdevops/vote:v2" ] && ok "Deployment shop-canary runs schoolofdevops/vote:v2" || no "Deployment shop-canary runs schoolofdevops/vote:v2 (found: ${cimg:-none})"
capp=$(jp -n m7-task get deployment shop-canary -o jsonpath='{.spec.template.metadata.labels.app}')
ctrack=$(jp -n m7-task get deployment shop-canary -o jsonpath='{.spec.template.metadata.labels.track}')
[ "$capp" = "shop" ] && ok "the canary Pods carry the label app=shop" || no "the canary Pods carry the label app=shop (found: ${capp:-none})"
[ "$ctrack" = "canary" ] && ok "the canary Pods carry the label track=canary" || no "the canary Pods carry the label track=canary (found: ${ctrack:-none})"

# Requirement 3: the Service is unchanged and reaches 5 ready Pods.
sel=$(jp -n m7-task get service shop -o jsonpath='{.spec.selector}')
[ "$sel" = '{"app":"shop"}' ] && ok "Service shop still selects app=shop and nothing else" || no "Service shop still selects app=shop and nothing else (found: ${sel:-none})"
ready=$(jp -n m7-task get endpointslice -l kubernetes.io/service-name=shop -o jsonpath='{range .items[*].endpoints[*]}{.conditions.ready}{"\n"}{end}' | grep -c true)
[ "$ready" = "5" ] && ok "Service shop has 5 ready endpoints" || no "Service shop has 5 ready endpoints (found: ${ready:-0})"

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m7-lab; do
  $K -n "$ns" get deployment shop-canary >/dev/null 2>&1 && stray="$stray $ns"
done
[ -z "$stray" ] && ok "no stray shop-canary in another namespace" || no "no stray shop-canary in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
