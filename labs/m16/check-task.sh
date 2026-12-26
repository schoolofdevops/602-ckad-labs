#!/usr/bin/env bash
# labs/m16/check-task.sh: score the closing timed task of the m16 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m16
K="kubectl --context $CTX"
N="-n m16-task"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
j() { $K $N get service "$1" -o jsonpath="$2" 2>/dev/null; }
# Ready endpoint addresses behind a Service (a fix made a moment ago gets a few seconds to show).
ready_count() {
  for _ in 1 2 3 4 5 6 7 8; do
    c=$($K $N get endpointslices -l "kubernetes.io/service-name=$1" -o jsonpath='{range .items[*].endpoints[?(@.conditions.ready==true)]}{.addresses[0]}{"\n"}{end}' 2>/dev/null | grep -c . || true)
    [ "$c" != 0 ] && break
    sleep 2
  done
  echo "${c:-0}"
}
answers() { $K $N exec probe -- wget -T 3 -qO- "http://$1" 2>/dev/null; }

# Task 1: the Service catalog
[ "$(j catalog '{.spec.type}')" = "ClusterIP" ] && ok "Service catalog exists and is of type ClusterIP" || no "Service catalog exists and is of type ClusterIP (in namespace m16-task)"
[ "$(j catalog '{.spec.ports[0].port}')" = "9090" ] && ok "catalog listens on port 9090" || no "catalog listens on port 9090 (found: $(j catalog '{.spec.ports[0].port}'))"
[ "$(j catalog '{.spec.ports[0].targetPort}')" = "80" ] && ok "catalog forwards to container port 80" || no "catalog forwards to container port 80 (found: $(j catalog '{.spec.ports[0].targetPort}'))"
c=$(ready_count catalog)
[ "$c" = 2 ] && ok "catalog has 2 ready endpoints" || no "catalog has 2 ready endpoints (found: $c)"
case "$(answers catalog:9090)" in *"Welcome to nginx"*) ok "http://catalog:9090 answers" ;; *) no "http://catalog:9090 answers" ;; esac

# Task 2: the Service orders
c=$(ready_count orders)
[ "$c" = 1 ] && ok "orders has 1 ready endpoint" || no "orders has 1 ready endpoint (found: $c)"
case "$(answers orders)" in *"Welcome to nginx"*) ok "http://orders answers" ;; *) no "http://orders answers" ;; esac
gen=$($K $N get deployment orders -o jsonpath='{.metadata.generation}' 2>/dev/null)
[ "$gen" = 1 ] && ok "the Deployment orders was not changed" || no "the Deployment orders was not changed (its generation is ${gen:-missing}, it must stay 1)"

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m16-lab; do
  $K -n "$ns" get service catalog >/dev/null 2>&1 && stray="$stray $ns"
done
[ -z "$stray" ] && ok "no stray Service catalog in another namespace" || no "no stray Service catalog in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
