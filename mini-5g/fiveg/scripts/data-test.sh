#!/bin/bash
set -euo pipefail
num="${1:-1}"; mode="${2:-all}"
[[ "$num" =~ ^[1-5]$ ]] || exit 2
n="mini5g-ue-$num"; dest=172.30.12.10
# The PDU interface/IP is discovered, never guessed.
iface=$(docker exec "$n" ip -o -4 addr show | awk '$2 ~ /^uesimtun/ {print $2;exit}')
test -n "$iface" || { echo "Aucune interface PDU";exit 1; }
ip=$(docker exec "$n" ip -o -4 addr show dev "$iface" | awk '{split($4,a,"/"); print a[1];exit}')
# A deterministic /32 route forces the lab destination into the PDU tunnel.
docker exec "$n" ip route replace "$dest/32" dev "$iface" src "$ip"
docker exec "$n" ip route get "$dest" from "$ip"
case "$mode" in
 all|ping) docker exec "$n" ping -I "$iface" -c 4 -W 2 "$dest";;
esac
if [[ "$mode" == all ]]; then
  docker exec "$n" curl --interface "$iface" --max-time 10 -fsS "http://$dest:8080/"
  docker exec "$n" curl --interface "$iface" --max-time 20 -fsS -o /tmp/test.bin "http://$dest:8080/test.bin"
  docker exec "$n" wc -c /tmp/test.bin
fi
if [[ "$mode" == all || "$mode" == tcp ]]; then
  docker exec "$n" iperf3 -c "$dest" -p "$((5200+num))" -B "$ip" -t 5 -J
fi
if [[ "$mode" == all || "$mode" == udp ]]; then
  docker exec "$n" iperf3 -c "$dest" -p "$((5200+num))" -B "$ip" -u -b 2M -t 5 -J
fi
