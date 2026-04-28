#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

COUNT="${1:-1000}"

require_cmd uv
require_cmd python3

log_info "Installing/syncing Python dependencies with uv..."
uv sync
log_info "Seeding ${COUNT} products via scripts/03_seed_data.py ..."
uv run python "${SCRIPT_DIR}/03_seed_data.py" --count "${COUNT}"
