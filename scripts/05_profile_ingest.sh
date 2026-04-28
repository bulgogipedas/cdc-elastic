#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

EVENTS="${1:-300}"
CONNECT_URL="${CONNECT_URL:-http://localhost:8083}"
ES_URL="${ES_URL:-http://localhost:9200}"
DB_URL="${DB_URL:-postgresql://postgres:postgres@localhost:5432/ecommerce}"
TIMEOUT_SEC="${TIMEOUT_SEC:-120}"

require_cmd podman
require_cmd curl
require_cmd python3

if ! [[ "${EVENTS}" =~ ^[0-9]+$ ]] || [ "${EVENTS}" -le 0 ]; then
  log_error "Usage: $0 [positive_integer_events]"
  exit 1
fi

TOKEN="cdc-prof-$(date +%s)"
START_MS="$(millis_now)"

log_info "Profiling ${EVENTS} update events with token ${TOKEN}"

DB_START_MS="$(millis_now)"
podman exec cdc_postgres psql "${DB_URL}" -v "ON_ERROR_STOP=1" -c "
WITH picked AS (
  SELECT id
  FROM products
  ORDER BY random()
  LIMIT ${EVENTS}
)
UPDATE products p
SET
  price = p.price + (1 + (random() * 100)::int),
  description = CONCAT(COALESCE(p.description, ''), ' [${TOKEN}]')
FROM picked
WHERE p.id = picked.id;
" >/dev/null
DB_END_MS="$(millis_now)"

log_info "DB write duration: $((DB_END_MS - DB_START_MS)) ms"
log_info "Waiting ES ingest propagation..."

elapsed=0
matched=0
while [ "${elapsed}" -lt "${TIMEOUT_SEC}" ]; do
  matched="$(curl -sS -X GET "${ES_URL}/products/_count" \
    -H "Content-Type: application/json" \
    -d "{\"query\":{\"query_string\":{\"query\":\"description:\\\"${TOKEN}\\\"\"}}}" \
    | python3 -c 'import json,sys; print(json.load(sys.stdin).get("count",0))')"

  if [ "${matched}" -ge "${EVENTS}" ]; then
    break
  fi
  sleep 2
  elapsed=$((elapsed + 2))
done

END_MS="$(millis_now)"

TOTAL_MS=$((END_MS - START_MS))
EPS="$(python3 - <<PY
events=${EVENTS}
ms=${TOTAL_MS}
print(round(events / (ms / 1000), 2) if ms > 0 else 0)
PY
)"

echo
echo "=== CDC Ingest Profile ==="
echo "Events target           : ${EVENTS}"
echo "Events seen in ES       : ${matched}"
echo "DB write time (ms)      : $((DB_END_MS - DB_START_MS))"
echo "End-to-end time (ms)    : ${TOTAL_MS}"
echo "Approx events/sec       : ${EPS}"
echo "Timeout (sec)           : ${TIMEOUT_SEC}"
echo
echo "Sink connector status snapshot:"
curl -sS "${CONNECT_URL}/connectors/ecommerce-es-sink/status" | python3 -m json.tool || true

if [ "${matched}" -lt "${EVENTS}" ]; then
  log_warn "ES did not catch up to target within timeout."
  exit 1
fi
