#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
command -v terraform; command -v docker; command -v python3
docker info --format 'OS={{.OSType}} CPU={{.NCPU}} RAM={{.MemTotal}}'
terraform version; uname -a; free -h
ip -4 route
docker network ls
ss -ltn
test "$(docker info --format '{{.OSType}}')" = linux
mkdir -p runtime captures
# Don't delete any existing network: use unique disposable names.
net="mini5g-probe-$$"; serv="mini5g-probe-server-$$"
cleanup(){ docker rm -f "$serv" >/dev/null 2>&1 || true; docker network rm "$net" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker pull python:3.12.9-slim
docker network create "$net" >/dev/null
docker run -d --name "$serv" --network "$net" python:3.12.9-slim python -c 'import socket;s=socket.socket(socket.AF_INET,socket.SOCK_STREAM,132);s.bind(("0.0.0.0",38412));s.listen(1);c,_=s.accept();assert c.recv(4)==b"5G!!";c.sendall(b"OK")' >/dev/null
sleep 2
docker run --rm --network "$net" --cap-add NET_ADMIN --device /dev/net/tun python:3.12.9-slim python -c '
import socket,sys,os,fcntl,struct
s=socket.socket(socket.AF_INET,socket.SOCK_STREAM,132)
s.settimeout(5);s.connect((sys.argv[1],38412));s.sendall(b"5G!!");assert s.recv(2)==b"OK";print("SCTP inter-conteneurs OK")
fd=os.open("/dev/net/tun",os.O_RDWR)
fcntl.ioctl(fd,0x400454ca,struct.pack("16sH",b"probe0",0x0001|0x1000));print("TUN + NET_ADMIN OK")
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);s.bind(("0.0.0.0",2152));print("UDP/2152 bind OK (pas encore GTP-U)")
' "$serv"
echo 'Preflight SCTP/TUN/UDP valide. Verifier routes existantes et ports avant apply.'
