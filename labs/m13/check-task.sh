#!/usr/bin/env bash
# labs/m13/check-task.sh: score the closing timed task of the m13 lab. Run it after you stop the timer.
# Prints PASS or FAIL for each requirement, and exits 1 if any one fails.
CTX=kind-ckad-m13
K="kubectl --context $CTX"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CI=system:serviceaccount:m13-task:ci-runner
AU=system:serviceaccount:m13-task:auditor
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=1; }
# can WHO VERB RESOURCE NAMESPACE WANTED
can() {
  local got
  got=$($K auth can-i "$2" "$3" --as="$1" -n "$4" 2>/dev/null)
  if [ "$got" = "$5" ]; then ok "${1##*:} $2 $3 in $4: $5"; else no "${1##*:} $2 $3 in $4: wanted $5 (got: ${got:-nothing})"; fi
}

# Task 1: Role ci-role and RoleBinding ci-binding for ci-runner.
$K -n m13-task get role ci-role >/dev/null 2>&1 && ok "Role ci-role exists in m13-task" || no "Role ci-role exists in m13-task"
rb=$($K -n m13-task get rolebinding ci-binding -o jsonpath='{.roleRef.kind}/{.roleRef.name} {.subjects[0].kind}/{.subjects[0].name}' 2>/dev/null)
[ "$rb" = "Role/ci-role ServiceAccount/ci-runner" ] && ok "RoleBinding ci-binding gives Role ci-role to ServiceAccount ci-runner" || no "RoleBinding ci-binding gives Role ci-role to ServiceAccount ci-runner (found: ${rb:-nothing})"
for v in get list create delete; do
  for r in pods configmaps; do can "$CI" "$v" "$r" m13-task yes; done
done
can "$CI" update pods m13-task no
can "$CI" patch configmaps m13-task no
can "$CI" get secrets m13-task no
can "$CI" delete deployments.apps m13-task no
can "$CI" get pods m13-lab no
can "$CI" get pods default no

# Task 2: auditor reads through the ClusterRole view, in m13-task only.
rb=$($K -n m13-task get rolebinding audit-binding -o jsonpath='{.roleRef.kind}/{.roleRef.name} {.subjects[0].kind}/{.subjects[0].name}' 2>/dev/null)
[ "$rb" = "ClusterRole/view ServiceAccount/auditor" ] && ok "RoleBinding audit-binding gives ClusterRole view to ServiceAccount auditor" || no "RoleBinding audit-binding gives ClusterRole view to ServiceAccount auditor (found: ${rb:-nothing})"
can "$AU" get pods m13-task yes
can "$AU" list deployments.apps m13-task yes
can "$AU" get secrets m13-task no
can "$AU" delete pods m13-task no
can "$AU" get pods m13-lab no
crb=$($K get clusterrolebinding -o jsonpath='{range .items[*]}{.subjects[*].name}{"\n"}{end}' 2>/dev/null | tr ' ' '\n' | grep -cx -e ci-runner -e auditor)
[ "$crb" = 0 ] && ok "no ClusterRoleBinding names ci-runner or auditor" || no "no ClusterRoleBinding names ci-runner or auditor (found $crb)"

# Task 3: the answer file.
ans=$({ tr -d '[:space:]' < "$HERE/work/answer.txt"; } 2>/dev/null)
[ "$ans" = no ] && ok "labs/m13/work/answer.txt holds the answer no" || no "labs/m13/work/answer.txt holds the answer no (found: ${ans:-nothing})"

[ "$fail" = 0 ] && echo "All requirements met." || echo "Some requirements are not met. Read the FAIL lines, fix, run this script again."
exit "$fail"
