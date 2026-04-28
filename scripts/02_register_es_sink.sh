#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

CONNECT_URL="${CONNECT_URL:-http://localhost:8083}"
ES_URL="${ES_URL:-http://localhost:9200}"

require_cmd curl
require_cmd python3
require_cmd rg

log_info "Waiting for Elasticsearch at ${ES_URL}..."
wait_for_http "${ES_URL}/_cluster/health" 180 2 || die "Elasticsearch is not reachable."

log_info "Creating products index (idempotent)..."
curl -sS -X PUT "${ES_URL}/products" \
  -H "Content-Type: application/json" \
  -d '{
    "settings": {
      "number_of_shards": 1,
      "number_of_replicas": 0
    },
    "mappings": {
      "properties": {
        "id": { "type": "integer" },
        "name": { "type": "text", "fields": { "keyword": { "type": "keyword" } } },
        "description": { "type": "text" },
        "price": { "type": "double" },
        "category_id": { "type": "integer" },
        "category_name": { "type": "keyword" },
        "sku": { "type": "keyword" },
        "image_url": { "type": "keyword" },
        "is_active": { "type": "boolean" },
        "stock_quantity": { "type": "integer" },
        "created_at": { "type": "date" },
        "updated_at": { "type": "date" }
      }
    }
  }' | python3 -m json.tool || true

# Cleanup old index name from earlier sink config to keep ES namespace clean.
if curl -fsS "${ES_URL}/ecommerce.public.products" >/dev/null 2>&1; then
  log_info "Removing legacy index ecommerce.public.products..."
  curl -sS -X DELETE "${ES_URL}/ecommerce.public.products" | python3 -m json.tool || true
fi

log_info "Waiting for Kafka Connect at ${CONNECT_URL}..."
wait_for_http "${CONNECT_URL}/connectors/" 180 2 || die "Kafka Connect is not reachable."

response="$(curl -sS -X PUT "${CONNECT_URL}/connectors/ecommerce-es-sink/config" \
  -H "Content-Type: application/json" \
  -d '{
    "connector.class": "io.confluent.connect.elasticsearch.ElasticsearchSinkConnector",
    "topics": "ecommerce.public.products",
    "connection.url": "http://elasticsearch:9200",
    "key.ignore": "false",
    "schema.ignore": "true",
    "type.name": "_doc",
    "behavior.on.null.values": "delete",
    "behavior.on.malformed.documents": "ignore",
    "write.method": "upsert",
    "max.in.flight.requests": "1",
    "external.resource.usage": "INDEX",
    "topic.to.external.resource.mapping": "ecommerce.public.products:products",
    "transforms": "extractKey,castKey",
    "transforms.extractKey.type": "org.apache.kafka.connect.transforms.ExtractField$Key",
    "transforms.extractKey.field": "id",
    "transforms.castKey.type": "org.apache.kafka.connect.transforms.Cast$Key",
    "transforms.castKey.spec": "string",
    "key.converter": "org.apache.kafka.connect.json.JsonConverter",
    "key.converter.schemas.enable": "false",
    "value.converter": "org.apache.kafka.connect.json.JsonConverter",
    "value.converter.schemas.enable": "false"
  }')"

echo "${response}" | python3 -m json.tool

if echo "${response}" | rg -q '"error_code"'; then
  echo ""
  log_error "Failed to create sink connector. Most likely Elasticsearch Sink plugin is missing."
  log_error "Expected class: io.confluent.connect.elasticsearch.ElasticsearchSinkConnector"
  log_error "This project auto-installs plugin via kafka-connect Dockerfile."
  die "Try: podman compose build kafka-connect && podman compose up -d kafka-connect"
fi

echo ""
log_info "Sink connector status:"
curl -sS "${CONNECT_URL}/connectors/ecommerce-es-sink/status" | python3 -m json.tool
