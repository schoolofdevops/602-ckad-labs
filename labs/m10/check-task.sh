#!/usr/bin/env bash
# labs/m10/check-task.sh: score the closing timed task of the m10 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails. It never prints a Secret value.
CTX=kind-ckad-m10
K="kubectl --context $CTX -n m10-task"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }

# Requirement 1: the ConfigMap and the Secret.
v=$($K get configmap shop-config -o jsonpath='{.data.LOG_LEVEL}' 2>/dev/null)
[ "$v" = "debug" ] && ok "ConfigMap shop-config has LOG_LEVEL=debug" || no "ConfigMap shop-config has LOG_LEVEL=debug (found: ${v:-no such key})"
v=$($K get configmap shop-config -o jsonpath='{.data.REGION}' 2>/dev/null)
[ "$v" = "eu-west" ] && ok "ConfigMap shop-config has REGION=eu-west" || no "ConfigMap shop-config has REGION=eu-west (found: ${v:-no such key})"
t=$($K get secret shop-secret -o jsonpath='{.type}' 2>/dev/null)
[ "$t" = "Opaque" ] && ok "Secret shop-secret is a generic Secret" || no "Secret shop-secret is a generic Secret (type: ${t:-no such Secret})"
v=$($K get secret shop-secret -o jsonpath='{.data.DB_PASSWORD}' 2>/dev/null | base64 -d 2>/dev/null)
[ "$v" = "not-a-real-password" ] && ok "Secret shop-secret holds the key DB_PASSWORD with the given value" || no "Secret shop-secret holds the key DB_PASSWORD with the given value (the key is missing or the value differs)"

# Requirement 2: the Deployment takes every key of the ConfigMap and the one Secret key.
# Either way is right: envFrom, or one env entry for each key (what kubectl set env --from writes).
ef=$($K get deployment shop-api -o jsonpath='{.spec.template.spec.containers[?(@.name=="api")].envFrom[*].configMapRef.name} {.spec.template.spec.containers[?(@.name=="api")].env[*].valueFrom.configMapKeyRef.name}' 2>/dev/null)
case " $ef " in *" shop-config "*) ok "container api takes the keys of shop-config" ;; *) no "container api takes the keys of shop-config (found: ${ef:-no reference to a ConfigMap})" ;; esac
sk=$($K get deployment shop-api -o jsonpath='{.spec.template.spec.containers[?(@.name=="api")].env[?(@.name=="DB_PASSWORD")].valueFrom.secretKeyRef.name}/{.spec.template.spec.containers[?(@.name=="api")].env[?(@.name=="DB_PASSWORD")].valueFrom.secretKeyRef.key}' 2>/dev/null)
[ "$sk" = "shop-secret/DB_PASSWORD" ] && ok "DB_PASSWORD comes from the key DB_PASSWORD of shop-secret" || no "DB_PASSWORD comes from the key DB_PASSWORD of shop-secret (found: ${sk:-no such variable})"

# The change reached running Pods: wait for the rollout, then read the variable names of one Pod (not the values of the Secret).
$K rollout status deployment/shop-api --timeout=90s >/dev/null 2>&1
names=$($K exec deploy/shop-api -c api -- env 2>/dev/null | cut -d= -f1)
case "$names" in *LOG_LEVEL*REGION*|*REGION*LOG_LEVEL*) ok "a running Pod has LOG_LEVEL and REGION" ;; *) no "a running Pod has LOG_LEVEL and REGION (the Pod was not restarted, or the keys are not loaded)" ;; esac
case "$names" in *DB_PASSWORD*) ok "a running Pod has DB_PASSWORD" ;; *) no "a running Pod has DB_PASSWORD" ;; esac

# The other fields are kept.
r=$($K get deployment shop-api -o jsonpath='{.spec.replicas}' 2>/dev/null)
[ "$r" = "2" ] && ok "replicas is still 2" || no "replicas is still 2 (found: ${r:-none})"
img=$($K get deployment shop-api -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null)
[ "$img" = "schoolofdevops/vote:v1" ] && ok "the image is still schoolofdevops/vote:v1" || no "the image is still schoolofdevops/vote:v1 (found: ${img:-none})"
cpu=$($K get deployment shop-api -o jsonpath='{.spec.template.spec.containers[0].resources.requests.cpu}' 2>/dev/null)
mem=$($K get deployment shop-api -o jsonpath='{.spec.template.spec.containers[0].resources.requests.memory}' 2>/dev/null)
[ "$cpu" = "20m" ] && [ "$mem" = "32Mi" ] && ok "the resource requests are still 20m and 32Mi" || no "the resource requests are still 20m and 32Mi (found: ${cpu:-none} and ${mem:-none})"
lab=$($K get deployment shop-api -o jsonpath='{.metadata.labels.app}' 2>/dev/null)
[ "$lab" = "shop-api" ] && ok "the label app=shop-api is still there" || no "the label app=shop-api is still there (found: ${lab:-none})"
ready=$($K get deployment shop-api -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
[ "$ready" = "2" ] && ok "2 Pods are Ready" || no "2 Pods are Ready (found: ${ready:-0})"

# Right answer in the wrong place scores nothing.
stray=""
for ns in default m10-lab; do
  $K get configmap shop-config -n "$ns" >/dev/null 2>&1 && stray="$stray $ns"
done
[ -z "$stray" ] && ok "no stray shop-config in another namespace" || no "no stray shop-config in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
