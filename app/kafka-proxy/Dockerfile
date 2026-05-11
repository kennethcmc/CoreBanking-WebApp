# Stage 1: Build kafka-proxy binary from source
FROM golang:1.23-alpine AS builder
ARG KAFKA_PROXY_VERSION=v0.4.3
RUN apk add --no-cache git make bash
WORKDIR /src
RUN git clone --depth 1 --branch ${KAFKA_PROXY_VERSION} https://github.com/grepplabs/kafka-proxy.git . \
 && CGO_ENABLED=0 go build -ldflags="-s -w" -o /usr/local/bin/kafka-proxy .

# Stage 2: Runtime image
FROM alpine:3.19

# Install Azure CLI dependencies, bash, and jq
RUN apk add --no-cache ca-certificates py3-pip gcc musl-dev python3-dev libffi-dev openssl-dev jq curl bash \
 && pip3 install --no-cache-dir azure-cli --break-system-packages \
 && addgroup -g 65532 -S kafkaproxy \
 && adduser -u 65532 -S -G kafkaproxy kafkaproxy -h /home/kafkaproxy

COPY --from=builder /usr/local/bin/kafka-proxy /usr/local/bin/kafka-proxy
COPY entrypoint.sh /usr/local/bin/entrypoint.sh

# Strip CRLF line endings and set permissions
RUN sed -i 's/\r$//' /usr/local/bin/entrypoint.sh \
 && chmod +x /usr/local/bin/entrypoint.sh

# Document the ports the proxy will listen on
EXPOSE 8443 8082 8083 8084 8085

# Switch to non-root user and set HOME for az cli token storage
USER kafkaproxy
ENV HOME=/home/kafkaproxy

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
