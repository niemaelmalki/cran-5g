FROM ubuntu:24.04
ARG DEBIAN_FRONTEND=noninteractive
ARG UERANSIM_TAG=v3.2.8
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates git build-essential cmake libsctp-dev lksctp-tools iproute2 iputils-ping curl iperf3 netcat-openbsd tcpdump python3 procps && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch "$UERANSIM_TAG" https://github.com/aligungr/UERANSIM.git /src/UERANSIM && cd /src/UERANSIM && make -j2 && mkdir -p /opt/ueransim && cp -a build/. /opt/ueransim/ && git rev-parse HEAD > /opt/ueransim/REVISION && rm -rf /src/UERANSIM
ENV PATH="/opt/ueransim:${PATH}"
WORKDIR /opt/ueransim
COPY entry.sh /usr/local/bin/ran-entry
RUN chmod +x /usr/local/bin/ran-entry
ENTRYPOINT ["/usr/local/bin/ran-entry"]
