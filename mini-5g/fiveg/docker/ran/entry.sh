#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
gnb) exec nr-gnb -c /config/gnb.yaml ;;
ue) exec nr-ue -c "/config/${2:?UE config}" ;;
*) exit 2 ;;
esac
