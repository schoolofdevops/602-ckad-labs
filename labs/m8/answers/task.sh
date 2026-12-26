#!/usr/bin/env bash
# Working answer of the timed task in the m8 lab. Run it only after you tried the task yourself.
set -euo pipefail
kubectl config use-context kind-ckad-m8
helm repo add podinfo https://stefanprodan.github.io/podinfo
helm repo update
helm install task-app podinfo/podinfo --version 7.1.0 -n m8-task --set replicaCount=2 --set ui.message=hello
helm upgrade task-app podinfo/podinfo --version 7.1.0 -n m8-task --reuse-values --set ui.message=upgraded
helm uninstall old-app -n m8-task
