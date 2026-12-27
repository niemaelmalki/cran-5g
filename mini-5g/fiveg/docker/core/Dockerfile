FROM ubuntu:24.04
ARG DEBIAN_FRONTEND=noninteractive
ARG OPEN5GS_TAG=v2.7.6
RUN apt-get update && apt-get install -y --no-install-recommends git ca-certificates build-essential python3 python3-pip python3-yaml python3-setuptools python3-wheel meson ninja-build cmake flex bison pkg-config libsctp-dev lksctp-tools libgnutls28-dev libgcrypt20-dev libssl-dev libmongoc-dev libbson-dev libyaml-dev libnghttp2-dev libmicrohttpd-dev libcurl4-gnutls-dev libtins-dev libtalloc-dev libidn-dev iproute2 iptables tcpdump curl netcat-openbsd procps && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch "$OPEN5GS_TAG" https://github.com/open5gs/open5gs.git /src/open5gs && cd /src/open5gs && meson setup build --prefix=/opt/open5gs && ninja -C build -j 2 && ninja -C build install && git rev-parse HEAD > /opt/open5gs/REVISION && rm -rf /src/open5gs
ENV PATH="/opt/open5gs/bin:${PATH}"
COPY render.py /usr/local/bin/render.py
COPY entry.sh /usr/local/bin/entry.sh
RUN chmod +x /usr/local/bin/entry.sh
ENTRYPOINT ["/usr/local/bin/entry.sh"]
