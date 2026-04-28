#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
COMPOSE_FILE="${ROOT_DIR}/docker-compose.yml"

require_cmd podman
require_cmd curl

log_info "Starting stack with podman compose..."
podman compose -f "${COMPOSE_FILE}" up -d

log_info "Waiting for Elasticsearch..."
wait_for_http "http://localhost:9200/_cluster/health" 180 2 || die "Elasticsearch is not ready."

log_info "Waiting for Kafka Connect API..."
wait_for_http "http://localhost:8083/" 300 2 || die "Kafka Connect API is not ready."

log_info "Registering Debezium source connector..."
"${SCRIPT_DIR}/01_register_debezium.sh"

log_info "Registering Elasticsearch sink connector..."
"${SCRIPT_DIR}/02_register_es_sink.sh"

log_info "Seeding initial ecommerce dataset..."
"${SCRIPT_DIR}/03_seed_data.sh" 1000

log_info "Running smoke test..."
"${SCRIPT_DIR}/06_smoke_test.sh"

log_info "Bootstrap completed successfully."
