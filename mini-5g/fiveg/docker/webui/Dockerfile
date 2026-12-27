FROM node:22.14.0-bookworm-slim
ARG OPEN5GS_TAG=v2.7.6
RUN apt-get update && apt-get install -y --no-install-recommends git ca-certificates && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch "$OPEN5GS_TAG" https://github.com/open5gs/open5gs.git /src && cp -a /src/webui /app && rm -rf /src
WORKDIR /app
RUN npm ci
ENV HOSTNAME=0.0.0.0 PORT=9999 DB_URI=mongodb://172.30.10.5/open5gs
EXPOSE 9999
CMD ["npm","run","dev"]
