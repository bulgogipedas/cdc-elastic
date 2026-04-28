#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

CONNECT_URL="${CONNECT_URL:-http://localhost:8083}"

require_cmd curl
require_cmd python3

log_info "Waiting for Kafka Connect at ${CONNECT_URL}..."
wait_for_http "${CONNECT_URL}/connectors/" 180 2 || die "Kafka Connect is not reachable."

curl -sS -X PUT "${CONNECT_URL}/connectors/ecommerce-postgres-source/config" \
  -H "Content-Type: application/json" \
  -d '{
    "connector.class": "io.debezium.connector.postgresql.PostgresConnector",
    "database.hostname": "postgres",
    "database.port": "5432",
    "database.user": "postgres",
    "database.password": "postgres",
    "database.dbname": "ecommerce",
    "database.server.name": "ecommerce",
    "topic.prefix": "ecommerce",
    "slot.name": "dbz_ecommerce_slot",
    "publication.name": "dbz_publication",
    "plugin.name": "pgoutput",
    "decimal.handling.mode": "double",
    "table.include.list": "public.products,public.categories,public.stock",
    "include.schema.changes": "false",
    "tombstones.on.delete": "true",
    "transforms": "unwrap",
    "transforms.unwrap.type": "io.debezium.transforms.ExtractNewRecordState",
    "transforms.unwrap.drop.tombstones": "false",
    "transforms.unwrap.delete.handling.mode": "rewrite",
    "key.converter": "org.apache.kafka.connect.json.JsonConverter",
    "key.converter.schemas.enable": "false",
    "value.converter": "org.apache.kafka.connect.json.JsonConverter",
    "value.converter.schemas.enable": "false"
  }' | python3 -m json.tool

echo ""
log_info "Source connector status:"

status_raw=""
for _ in $(seq 1 30); do
  status_raw="$(curl -sS "${CONNECT_URL}/connectors/ecommerce-postgres-source/status")"
  if echo "${status_raw}" | python3 -c 'import json,sys; d=json.load(sys.stdin); c=d.get("connector",{}).get("state"); t=(d.get("tasks") or [{}])[0].get("state"); raise SystemExit(0 if c=="RUNNING" and t=="RUNNING" else 1)'; then
    break
  fi
  sleep 1
done

echo "${status_raw}" | python3 -m json.tool
