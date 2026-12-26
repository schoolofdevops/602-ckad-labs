#!/usr/bin/env bash
# labs/m4/check-task.sh: score the closing timed task of the m4 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m4
K="kubectl --context $CTX"
N="-n m4-task"
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }

# Requirement 1: you switched to the context the task names, with the namespace the task names.
cur=$(kubectl config current-context 2>/dev/null)
[ "$cur" = "ckad-task" ] && ok "your current context is ckad-task" || no "your current context is ckad-task (found: ${cur:-none})"
ns=$(kubectl config view --minify -o jsonpath='{..namespace}' 2>/dev/null)
[ "$ns" = "m4-task" ] && ok "the context uses the namespace m4-task" || no "the context uses the namespace m4-task (found: ${ns:-none})"

# Requirement 2: the Pod runs. Give a Pod that was just replaced a moment to start.
$K $N wait --for=condition=Ready pod/report --timeout=45s >/dev/null 2>&1
phase=$($K $N get pod report -o jsonpath='{.status.phase}' 2>/dev/null)
ready=$($K $N get pod report -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
[ "$phase" = "Running" ] && [ "$ready" = "True" ] && ok "Pod report is Running and Ready in m4-task" || no "Pod report is Running and Ready in m4-task (phase: ${phase:-missing}, ready: ${ready:-none})"

# Requirement 3: the init container.
img=$($K $N get pod report -o jsonpath='{.spec.initContainers[?(@.name=="seed")].image}' 2>/dev/null)
case "$img" in busybox:1.37.0|docker.io/library/busybox:1.37.0) ok "an init container seed uses the image busybox:1.37.0" ;; *) no "an init container seed uses the image busybox:1.37.0 (found: ${img:-no init container seed})" ;; esac
done_reason=$($K $N get pod report -o jsonpath='{.status.initContainerStatuses[?(@.name=="seed")].state.terminated.reason}' 2>/dev/null)
[ "$done_reason" = "Completed" ] && ok "the init container seed ran to completion" || no "the init container seed ran to completion (found: ${done_reason:-not finished})"
out=$($K $N exec report -c app -- wget -qO- http://127.0.0.1:8080/index.html 2>/dev/null)
case "$out" in *"report ready"*) ok "the application serves the line report ready written by the init container" ;; *) no "the application serves the line report ready (got: ${out:-nothing})" ;; esac

# Requirement 4: the sidecar, in either form.
as_second=$($K $N get pod report -o jsonpath='{.spec.containers[?(@.name=="log-tail")].name}' 2>/dev/null)
as_native=$($K $N get pod report -o jsonpath='{.spec.initContainers[?(@.name=="log-tail")].restartPolicy}' 2>/dev/null)
as_init=$($K $N get pod report -o jsonpath='{.spec.initContainers[?(@.name=="log-tail")].name}' 2>/dev/null)
if [ -n "$as_second" ]; then ok "the sidecar log-tail is a second container"
elif [ "$as_native" = "Always" ]; then ok "the sidecar log-tail is an init container with restartPolicy Always"
elif [ -n "$as_init" ]; then no "log-tail is an init container without restartPolicy: Always, so it runs once and the Pod never starts the app"
else no "a sidecar named log-tail exists (as a second container or as an init container with restartPolicy Always)"; fi
logs=$($K $N logs report -c log-tail --tail=5 2>/dev/null)
case "$logs" in *heartbeat*) ok "kubectl logs report -c log-tail shows what the application writes" ;; *) no "kubectl logs report -c log-tail shows what the application writes (got: ${logs:-nothing})" ;; esac

# Requirement 5: the other fields are kept.
lbl=$($K $N get pod report -o jsonpath='{.metadata.labels.app}-{.metadata.labels.tier}' 2>/dev/null)
[ "$lbl" = "report-web" ] && ok "the labels app=report and tier=web are kept" || no "the labels app=report and tier=web are kept (found: ${lbl:-none})"
env=$($K $N get pod report -o jsonpath='{.spec.containers[?(@.name=="app")].env[?(@.name=="LOG_LEVEL")].value}' 2>/dev/null)
[ "$env" = "info" ] && ok "the environment variable LOG_LEVEL=info is kept on the container app" || no "the environment variable LOG_LEVEL=info is kept on the container app (found: ${env:-none})"
port=$($K $N get pod report -o jsonpath='{.spec.containers[?(@.name=="app")].ports[0].containerPort}' 2>/dev/null)
aimg=$($K $N get pod report -o jsonpath='{.spec.containers[?(@.name=="app")].image}' 2>/dev/null)
[ "$port" = "8080" ] && [ "$aimg" = "busybox:1.37.0" ] && ok "the container app keeps its image and port 8080" || no "the container app keeps its image and port 8080 (found: ${aimg:-none}, ${port:-none})"
vol=$($K $N get pod report -o jsonpath='{.spec.volumes[?(@.name=="data")].emptyDir}' 2>/dev/null)
[ -n "$vol" ] && ok "the volume data is kept" || no "the volume data is kept"

# Right answer in the wrong place scores nothing.
stray=""
for n in default m4-lab; do
  $K -n "$n" get pod report >/dev/null 2>&1 && stray="$stray $n"
done
[ -z "$stray" ] && ok "no stray report Pod in another namespace" || no "no stray report Pod in another namespace (found in:$stray)"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
