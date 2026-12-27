#!/usr/bin/env bash
set -euo pipefail
nf="${1:?network function required}"
case "$nf" in nrf|scp|amf|smf|upf|ausf|udm|udr|pcf|nssf|bsf) ;; *) exit 2;; esac
python3 /usr/local/bin/render.py "$nf"
if [[ "$nf" != nrf && "$nf" != upf ]]; then
  for i in {1..90}; do nc -z -w1 172.30.10.10 7777 && break; sleep 1; done
  nc -z -w1 172.30.10.10 7777
fi
if [[ "$nf" == udr || "$nf" == pcf ]]; then
  for i in {1..90}; do nc -z -w1 172.30.10.5 27017 && break; sleep 1; done
  nc -z -w1 172.30.10.5 27017
fi
if [[ "$nf" == upf ]]; then
  ip link show ogstun >/dev/null 2>&1 || ip tuntap add name ogstun mode tun
  ip addr replace 10.45.0.1/16 dev ogstun
  ip link set ogstun up
  # Only the isolated N6 data network. Internet is deliberately not allowed.
  n6=$(ip -o -4 addr show | awk '$4 ~ /^172\.30\.12\.14\// {print $2}')
  test -n "$n6"
  iptables -P FORWARD DROP
  iptables -C FORWARD -i ogstun -o "$n6" -s 10.45.0.0/16 -d 172.30.12.0/24 -j ACCEPT 2>/dev/null ||
    iptables -A FORWARD -i ogstun -o "$n6" -s 10.45.0.0/16 -d 172.30.12.0/24 -j ACCEPT
  iptables -C FORWARD -i "$n6" -o ogstun -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT 2>/dev/null ||
    iptables -A FORWARD -i "$n6" -o ogstun -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
  iptables -t nat -C POSTROUTING -s 10.45.0.0/16 -o "$n6" -j MASQUERADE 2>/dev/null ||
    iptables -t nat -A POSTROUTING -s 10.45.0.0/16 -o "$n6" -j MASQUERADE
fi
exec "open5gs-${nf}d" -c "/tmp/$nf.yaml"
