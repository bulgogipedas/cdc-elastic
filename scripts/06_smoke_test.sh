#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

CONNECT_URL="${CONNECT_URL:-http://localhost:8083}"
ES_URL="${ES_URL:-http://localhost:9200}"
MIN_DOCS="${MIN_DOCS:-1000}"
SEARCH_TERM="${SEARCH_TERM:-Sneakers}"
RETRY_SEC="${RETRY_SEC:-180}"

fail() {
  log_error "SMOKE TEST FAILED: $1"
  exit 1
}

info() {
  log_info "[smoke] $1"
}

require_cmd curl
require_cmd python3

wait_for_connect_api() {
  local elapsed=0
  while [ "${elapsed}" -lt "${RETRY_SEC}" ]; do
    if curl -sS "${CONNECT_URL}/" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done
  return 1
}

read_connector_state() {
  local connector_name="$1"
  local elapsed=0
  local status_raw=""

  while [ "${elapsed}" -lt "${RETRY_SEC}" ]; do
    if status_raw="$(curl -sS "${CONNECT_URL}/connectors/${connector_name}/status" 2>/dev/null)"; then
      if [ -n "${status_raw}" ] && echo "${status_raw}" | python3 -c 'import json,sys; json.load(sys.stdin)' >/dev/null 2>&1; then
        echo "${status_raw}" | python3 -c 'import json,sys; print(json.load(sys.stdin)["connector"]["state"])'
        return 0
      fi
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done

  return 1
}

info "Checking Elasticsearch health..."
es_status="$(curl -fsS "${ES_URL}/_cluster/health" | python3 -c 'import json,sys;print(json.load(sys.stdin).get("status","unknown"))')" \
  || fail "Elasticsearch is unreachable at ${ES_URL}"
info "Elasticsearch status: ${es_status}"

info "Checking Kafka Connect API readiness..."
wait_for_connect_api || fail "Kafka Connect API not ready at ${CONNECT_URL}"
info "Kafka Connect API ready"

info "Checking Debezium source connector state..."
source_state="$(read_connector_state "ecommerce-postgres-source")" \
  || fail "Cannot read source connector status"
[ "${source_state}" = "RUNNING" ] || fail "Source connector not RUNNING (state=${source_state})"
info "Source connector RUNNING"

info "Checking Elasticsearch sink connector state..."
sink_state="$(read_connector_state "ecommerce-es-sink")" \
  || fail "Cannot read sink connector status"
[ "${sink_state}" = "RUNNING" ] || fail "Sink connector not RUNNING (state=${sink_state})"
info "Sink connector RUNNING"

info "Checking indexed document count..."
doc_count="$(curl -fsS "${ES_URL}/products/_count" | python3 -c 'import json,sys;print(json.load(sys.stdin).get("count",0))')" \
  || fail "Cannot read products count from Elasticsearch"
[ "${doc_count}" -ge "${MIN_DOCS}" ] || fail "Document count ${doc_count} is below MIN_DOCS=${MIN_DOCS}"
info "Products indexed: ${doc_count}"

info "Running sample full-text search..."
search_hits="$(curl -fsS "${ES_URL}/products/_search?q=${SEARCH_TERM}&size=1" | python3 -c 'import json,sys;print(json.load(sys.stdin)["hits"]["total"]["value"])')" \
  || fail "Sample full-text query failed"
info "Sample query hits for '${SEARCH_TERM}': ${search_hits}"

info "Running sample price-range search..."
range_hits="$(curl -fsS -X GET "${ES_URL}/products/_search" \
  -H "Content-Type: application/json" \
  -d '{"query":{"range":{"price":{"gte":100000,"lte":500000}}},"size":1}' \
  | python3 -c 'import json,sys;print(json.load(sys.stdin)["hits"]["total"]["value"])')" \
  || fail "Price-range query failed"
info "Price-range query hits: ${range_hits}"

echo
echo "SMOKE TEST PASSED"
echo "- Elasticsearch healthy (${es_status})"
echo "- Source connector RUNNING"
echo "- Sink connector RUNNING"
echo "- products/_count = ${doc_count} (min ${MIN_DOCS})"
echo "- Sample search '${SEARCH_TERM}' hits = ${search_hits}"
echo "- Sample range query hits = ${range_hits}"
