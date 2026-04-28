#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

DB_URL="${DB_URL:-postgresql://postgres:postgres@localhost:5432/ecommerce}"

require_cmd podman

log_info "Simulating INSERT/UPDATE/DELETE in products table..."

podman exec cdc_postgres psql "${DB_URL}" -f /docker-entrypoint-initdb.d/01_schema.sql >/dev/null

DEMO_SUFFIX="$(date +%s)"

podman exec cdc_postgres psql "${DB_URL}" -c "
INSERT INTO products (name, description, price, category_id, category_name, sku, image_url, is_active, stock_quantity)
VALUES (
  'Sandal Slide Pria Local Brand',
  'Produk demo CDC insert untuk validasi realtime search.',
  199000,
  1,
  'Sepatu',
  'DEMO-INSERT-${DEMO_SUFFIX}',
  'https://picsum.photos/seed/demo-insert/400/300',
  true,
  55
);
"

podman exec cdc_postgres psql "${DB_URL}" -c "
UPDATE products
SET price = price + 10000,
    description = description || ' (updated by demo)',
    stock_quantity = GREATEST(stock_quantity - 2, 0)
WHERE id = (SELECT id FROM products ORDER BY id LIMIT 1);
"

podman exec cdc_postgres psql "${DB_URL}" -c "
WITH target AS (
  SELECT id FROM products ORDER BY id DESC LIMIT 1
)
DELETE FROM stock
WHERE product_id IN (SELECT id FROM target);
"

podman exec cdc_postgres psql "${DB_URL}" -c "
DELETE FROM products
WHERE id IN (SELECT id FROM products ORDER BY id DESC LIMIT 1);
"

log_info "Done. Wait a few seconds, then verify in Elasticsearch/Grafana."
