#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p captures
case "${1:-gnb}" in
gnb) n=mini5g-gnb; filter='sctp port 38412 or udp port 2152 or udp port 4997';;
upf) n=mini5g-upf; filter='udp port 2152 or udp port 8805 or net 10.45.0.0/16 or host 172.30.12.10';;
amf) n=mini5g-amf; filter='sctp port 38412 or tcp port 7777';;
*) echo "capture.sh gnb|upf|amf"; exit 2;;
esac
# Limited duration. Do not use -t (TTY corrupts binary PCAP).
docker exec "$n" timeout --signal=INT 45s tcpdump -i any -U -s 0 -w - "$filter" > "captures/${1:-gnb}.pcap" || test "$?" = 124
