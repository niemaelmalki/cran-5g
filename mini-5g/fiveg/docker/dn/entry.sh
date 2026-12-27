#!/usr/bin/env bash
set -euo pipefail
# Separate ports enable simultaneous iperf clients; no externally published port.
for p in 5201 5202 5203 5204 5205; do iperf3 -s -p "$p" & done
python3 -m http.server 8080 --bind 0.0.0.0 &
trap 'kill $(jobs -pr) 2>/dev/null || true; exit 0' TERM INT
wait -n
exit 1
