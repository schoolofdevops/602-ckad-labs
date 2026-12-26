#!/usr/bin/env bash
# labs/project/inject.sh: plant three faults in the running project, for the timed part of the lab.
#
# It changes three objects in namespace vote: the selector of the Service redis, the port of the Ingress vote and
# the ConfigMap name in the Deployment vote. It prints no hint about which. Run it once, after the lab has reached
# a working application. It needs the cluster of labs/project/setup.sh.
set -euo pipefail
CTX=kind-ckad-project
K="kubectl --context $CTX -n vote"
$K get service redis >/dev/null 2>&1 || { echo "inject: the Service redis is not there. Finish the earlier parts of the lab first." >&2; exit 1; }
$K get ingress vote >/dev/null 2>&1 || { echo "inject: the Ingress vote is not there. Finish the earlier parts of the lab first." >&2; exit 1; }
$K get deployment vote >/dev/null 2>&1 || { echo "inject: the Deployment vote is not there. Finish the earlier parts of the lab first." >&2; exit 1; }
$K patch service redis --type=merge -p '{"spec":{"selector":{"app":"redis-primary"}}}' >/dev/null
$K patch ingress vote --type=json -p '[{"op":"replace","path":"/spec/rules/0/http/paths/0/backend/service/port/number","value":8080}]' >/dev/null
$K patch deployment vote --type=json -p '[{"op":"replace","path":"/spec/template/spec/containers/0/envFrom/0/configMapRef/name","value":"vote-config"}]' >/dev/null
echo "inject: three faults are planted. Start your timer now."
