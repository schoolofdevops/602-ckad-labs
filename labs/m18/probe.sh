#!/usr/bin/env bash
# labs/m18/probe.sh <namespace> <pod> <target> [port]: ask a Redis server PING from inside a pod and say what happened.
# Example: bash labs/m18/probe.sh np-redis vote redis
# <target> is a Service name, a name with a namespace (redis.np-open) or an IP address. The port defaults to 6379.
# The test runs inside the pod, with a time limit, so a blocked connection never hangs your terminal.
ns="${1:?usage: bash labs/m18/probe.sh <namespace> <pod> <target> [port]}"
pod="${2:?usage: bash labs/m18/probe.sh <namespace> <pod> <target> [port]}"
target="${3:?usage: bash labs/m18/probe.sh <namespace> <pod> <target> [port]}"
port="${4:-6379}"
out=$(kubectl --context kind-ckad-m18 -n "$ns" exec "$pod" -- sh -c "echo PING | timeout 15 nc -w 2 $target $port 2>&1" 2>&1 || true)
case "$out" in
  *PONG*) echo "ALLOWED  $ns/$pod -> $target:$port (answer: +PONG)" ;;
  *"bad address"*) echo "NO NAME  $ns/$pod -> $target:$port (the name did not resolve)" ;;
  *) echo "BLOCKED  $ns/$pod -> $target:$port (no answer)" ;;
esac
