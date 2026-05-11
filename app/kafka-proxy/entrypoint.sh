#!/bin/bash
set -eu

# --- START: SELF-REGISTER DNS ---
echo "Fetching current ACI Private IP..."
echo "================ NETWORK DEBUG ================"
echo "Dumping all IPv4 interfaces:"
ip -4 addr show
echo "==============================================="
CURRENT_IP=$(ip -4 addr show eth0 | grep -oE "\b([0-9]{1,3}\.){3}[0-9]{1,3}\b" | head -n 1)
echo "IP is: $CURRENT_IP"

echo "Logging into Azure via Managed Identity..."
# Retry loop in case the metadata endpoint is slow to boot
max_retries=5
for ((i=1; i<=max_retries; i++)); do
    if az login --identity > /dev/null 2>&1; then
        echo "Azure login successful."
        break
    else
        echo "Azure login failed. Retrying in 5 seconds... ($i/$max_retries)"
        sleep 5
    fi
    if [ "$i" -eq "$max_retries" ]; then
        echo "CRITICAL: Failed to login via Managed Identity. DNS will not be updated."
        exit 1
    fi
done

# DNS_ZONE_NAME and DNS_RESOURCE_GROUP are injected by Terraform (per-node values)
: "${DNS_ZONE_NAME:?DNS_ZONE_NAME is required (e.g. tm-kafka-proxy-dev.generalbank.ca)}"
: "${DNS_RESOURCE_GROUP:?DNS_RESOURCE_GROUP is required}"

echo "Updating Private DNS Zone (${DNS_ZONE_NAME})..."
# Overwrite the root (@) A-record with the new IP
az network private-dns record-set a update \
  --resource-group "${DNS_RESOURCE_GROUP}" \
  --zone-name      "${DNS_ZONE_NAME}" \
  --name           "@" \
  --set aRecords[0].ipv4Address=$CURRENT_IP

echo "DNS updated successfully. Proceeding to start Kafka Proxy."
# --- END: SELF-REGISTER DNS ---


# Set default env vars
: "${PROXY_ADVERTISED_HOST:?PROXY_ADVERTISED_HOST is required}"
: "${PROXY_TLS_CERT_FILE:=/certs/tls.crt}"
: "${PROXY_TLS_KEY_FILE:=/certs/tls.key}"
: "${LOG_LEVEL:=info}"

# Upstream Kafka broker hostnames (Thought Machine managed Kafka via Google PSC).
# TM exposes Kafka on port 443 (TLS). Override per-environment if hostnames change.
: "${KAFKA_BOOTSTRAP_HOST:=bootstrap.oauth.kafka.maudie.staging.saas.tmachine.io}"
: "${KAFKA_BROKER_0_HOST:=broker-0.oauth.kafka.maudie.staging.saas.tmachine.io}"
: "${KAFKA_BROKER_1_HOST:=broker-1.oauth.kafka.maudie.staging.saas.tmachine.io}"
: "${KAFKA_BROKER_2_HOST:=broker-2.oauth.kafka.maudie.staging.saas.tmachine.io}"

# Start the proxy with explicit static mapping to satisfy AppGW Health Probes.
# Each mapping: <upstream-host>:<upstream-port>,<local-bind>:<local-port>,<advertised-host>:<advertised-port>
# Upstream port is always 443 — Thought Machine exposes Kafka over TLS on the HTTPS port.
exec /usr/local/bin/kafka-proxy server \
  --log-level="${LOG_LEVEL}" \
  --bootstrap-server-mapping="${KAFKA_BOOTSTRAP_HOST}:443,0.0.0.0:8443,${PROXY_ADVERTISED_HOST}:8443" \
  --bootstrap-server-mapping="${KAFKA_BROKER_0_HOST}:443,0.0.0.0:8082,${PROXY_ADVERTISED_HOST}:8082" \
  --bootstrap-server-mapping="${KAFKA_BROKER_1_HOST}:443,0.0.0.0:8083,${PROXY_ADVERTISED_HOST}:8083" \
  --bootstrap-server-mapping="${KAFKA_BROKER_2_HOST}:443,0.0.0.0:8084,${PROXY_ADVERTISED_HOST}:8084" \
  --proxy-listener-tls-enable \
  --proxy-listener-cert-file="${PROXY_TLS_CERT_FILE}" \
  --proxy-listener-key-file="${PROXY_TLS_KEY_FILE}" \
  --tls-enable
