#!/usr/bin/env bash
# labs/m17/break.sh: inject the fault of an optional section of the m17 lab.
#   bash labs/m17/break.sh host       Ingress site: its host has a typo (section: fix a 404)
#   bash labs/m17/break.sh class      Ingress orders: a class no controller serves, and a wrong backend port
#   bash labs/m17/break.sh restore    delete both Ingresses, inject nothing
# The cause is not printed: finding it is the exercise. Safe to run again. It touches no other Ingress.
set -euo pipefail
CTX=kind-ckad-m17
KN="kubectl --context $CTX -n m17-lab"
$KN get service result >/dev/null 2>&1 || { echo "break: no m17 cluster or no Service result; run bash labs/m17/setup.sh first" >&2; exit 1; }
what="${1:-}"
case "$what" in host|class|restore) ;; *) echo "usage: bash labs/m17/break.sh host|class|restore" >&2; exit 2;; esac

case "$what" in
  restore) $KN delete ingress site orders --ignore-not-found >/dev/null; echo "break: Ingresses site and orders removed."; exit 0 ;;
  host)  $KN delete ingress site --ignore-not-found >/dev/null
         $KN create ingress site --class=contour --rule="sit.example.test/*=vote:80" >/dev/null ;;
  class) $KN delete ingress orders --ignore-not-found >/dev/null
         $KN create ingress orders --class=nginx --rule="orders.example.test/*=result:8080" >/dev/null ;;
esac
echo "break: the fault is in place. Find the cause."
