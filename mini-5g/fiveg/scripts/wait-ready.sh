#!/bin/bash
set -euo pipefail
waithealthy() {
  local name="mini5g-$1" health
  for ((i=0;i<100;i++)); do
    health=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$name" 2>/dev/null || true)
    [[ "$health" == healthy ]] && return 0
    sleep 2
  done
  docker logs --tail 25 "$name" >&2 || true
  echo "Not ready: $name ($health)" >&2; return 1
}
case "${1:-}" in
 core) for n in nrf upf scp ausf udm udr pcf nssf bsf smf amf; do waithealthy "$n"; done ;;
 gnb) waithealthy gnb
      # SCTP association is not sufficient; check successful NG setup in gNB logs.
      for ((i=0;i<60;i++)); do
        docker logs mini5g-gnb 2>&1 | grep -Ei 'NG Setup procedure is successful|NG Setup Response' && exit 0
        sleep 2
      done
      echo "NG Setup non confirme" >&2; exit 1 ;;
 ue) for n in $(docker ps -a --filter label=lab.mini5g=true --format '{{.Names}}' | grep '^mini5g-ue-[1-5]$'); do waithealthy "${n#mini5g-}"; done ;;
 *) echo 'Usage: wait-ready.sh core|gnb|ue'; exit 2 ;;
esac
