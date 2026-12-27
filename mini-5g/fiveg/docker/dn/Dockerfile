FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends python3 iperf3 iproute2 iputils-ping tcpdump ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /srv
RUN python3 -c "from pathlib import Path; Path('index.html').write_text('Mini5G N6 : serveur de laboratoire'); Path('test.bin').write_bytes(b'5G-LAB' * 180000)"
COPY entry.sh /entry.sh
RUN chmod +x /entry.sh
ENTRYPOINT ["/entry.sh"]
