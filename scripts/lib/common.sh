#!/usr/bin/env bash

set -euo pipefail

timestamp() {
  date +"%Y-%m-%dT%H:%M:%S%z"
}

log_info() {
  echo "[$(timestamp)] [INFO] $*"
}

log_warn() {
  echo "[$(timestamp)] [WARN] $*" >&2
}

log_error() {
  echo "[$(timestamp)] [ERROR] $*" >&2
}

die() {
  log_error "$*"
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

wait_for_http() {
  local url="$1"
  local timeout_sec="${2:-120}"
  local interval_sec="${3:-2}"
  local elapsed=0

  while [ "${elapsed}" -lt "${timeout_sec}" ]; do
    if curl -fsS "${url}" >/dev/null 2>&1; then
      return 0
    fi
    sleep "${interval_sec}"
    elapsed=$((elapsed + interval_sec))
  done

  return 1
}

millis_now() {
  python3 - <<'PY'
import time
print(int(time.time() * 1000))
PY
}
