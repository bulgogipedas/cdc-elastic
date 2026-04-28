# CDC E-Commerce Search Pipeline

PostgreSQL -> Debezium -> Kafka -> Elasticsearch -> Kibana

Real-time product search index yang otomatis sinkron setiap ada perubahan di database, tanpa batch job/cron.

## Architecture

```text
PostgreSQL (WAL)
  -> Debezium Source Connector (Kafka Connect)
    -> Kafka topic ecommerce.public.products
      -> Elasticsearch Sink Connector (Kafka Connect)
        -> Elasticsearch index: products
          -> Kibana discover + dashboard
```

## Prerequisites

- Podman + Podman Compose plugin
- `curl`
- `uv` (Python package manager/runner)

## Project Structure

```text
.
├── docker-compose.yml
├── init-db/
│   └── 01_schema.sql
├── scripts/
│   ├── 01_register_debezium.sh
│   ├── 02_register_es_sink.sh
│   ├── 03_seed_data.py
│   ├── 03_seed_data.sh
│   ├── 04_demo_changes.sh
│   ├── 05_profile_ingest.sh
│   ├── 06_smoke_test.sh
│   └── 07_setup_kibana_assets.sh
├── kafka-connect/
│   └── Dockerfile
└── pyproject.toml
```

## Quick Start

```bash
# 0) (First time only) allow script execution
chmod +x scripts/*.sh

# 1) Start all services
podman compose build kafka-connect
podman compose up -d

# 2) Wait until healthy
podman compose ps

# 3) Register Debezium source connector
./scripts/01_register_debezium.sh

# 4) Create ES index + register ES sink connector
./scripts/02_register_es_sink.sh

# 5) Seed >=1000 products using uv + psycopg
./scripts/03_seed_data.sh 1000

# 6) Trigger demo CDC changes (insert/update/delete)
./scripts/04_demo_changes.sh

# 7) Profile ingest throughput + CDC propagation
./scripts/05_profile_ingest.sh 300

# 8) Run one-command smoke test
./scripts/06_smoke_test.sh

# 9) Setup Kibana data view + saved searches
./scripts/07_setup_kibana_assets.sh
```

## Script Engineering Standard

Semua script shell di `scripts/` sekarang mengikuti pola yang lebih production-minded:
- shared library `scripts/lib/common.sh` (logging, guard command, wait helper, fail-fast)
- timestamped logs (`INFO/WARN/ERROR`) untuk observability lokal
- reusable timeout/retry helper untuk endpoint readiness
- dependency checks di awal script (`curl`, `python3`, `uv`, `podman`, dll sesuai kebutuhan)

Ini menjaga script tetap ringan (bash-first) tapi maintainable untuk workflow tim data engineering.

## Service URLs

- Kafka UI: http://localhost:8080
- Kafka Connect REST: http://localhost:8083
- Schema Registry: http://localhost:8081
- Elasticsearch: http://localhost:9200
- Kibana: http://localhost:5601
- pgAdmin: http://localhost:5050 (`admin@local.dev` / `admin`)
- PostgreSQL: localhost:5432

### pgAdmin quick setup

1. Login ke pgAdmin (`admin@local.dev` / `admin`)
2. Add New Server:
   - Name: `cdc-postgres`
   - Host: `postgres`
   - Port: `5432`
   - Maintenance DB: `ecommerce`
   - Username: `postgres`
   - Password: `postgres`
3. Buka Query Tool, lalu coba:

```sql
INSERT INTO products (name, description, price, category_id, category_name, sku, image_url, is_active, stock_quantity)
VALUES (
  'Tas Selempang Pria Kulit Sintetis',
  'Input manual dari pgAdmin untuk uji CDC realtime',
  179000,
  4,
  'Tas',
  'PGADMIN-DEMO-001',
  'https://picsum.photos/seed/pgadmin-demo/400/300',
  true,
  42
);
```

Dalam beberapa detik, dokumen akan muncul di Elasticsearch dan bisa dilihat di Kibana.

## Verify Pipeline

```bash
# Connector status
curl -s http://localhost:8083/connectors/ecommerce-postgres-source/status | python3 -m json.tool
curl -s http://localhost:8083/connectors/ecommerce-es-sink/status | python3 -m json.tool

# Count documents in ES (should be >=1000 after seeding)
curl -s http://localhost:9200/products/_count | python3 -m json.tool

# Full-text search
curl -s "http://localhost:9200/products/_search?q=sneakers&pretty"

# Price range search
curl -s -X GET "http://localhost:9200/products/_search" \
  -H "Content-Type: application/json" \
  -d '{"query":{"range":{"price":{"gte":100000,"lte":500000}}}}'
```

## One-Command Smoke Test

```bash
./scripts/06_smoke_test.sh
```

Optional env overrides:

```bash
MIN_DOCS=1000 SEARCH_TERM=Wireless ./scripts/06_smoke_test.sh
```

## Notes

### Elasticsearch Sink Connector Plugin

Plugin ES sink sekarang auto-terpasang lewat build image custom di `kafka-connect/Dockerfile`.
Selama `podman compose build kafka-connect` berhasil, tidak perlu manual drop JAR.

Saat startup pertama, `kafka-connect` bisa butuh waktu lebih lama untuk scan plugin.
Jika sempat ada `empty reply`, tunggu hingga endpoint `http://localhost:8083/` merespons lalu ulangi script registrasi.

### CDC Behavior

- Debezium membaca PostgreSQL WAL (logical replication).
- `ExtractNewRecordState` dipakai untuk unwrap envelope Debezium.
- `behavior.on.null.values=delete` dipakai agar event delete menghapus dokumen di Elasticsearch.

### Kibana Visualization Flow

Untuk visualisasi tujuan CDC:

1. Buka Kibana: `http://localhost:5601`
2. Buka menu **Stack Management -> Data Views**
3. Buat data view baru:
   - Name: `products`
   - Index pattern: `products`
   - Time field: `updated_at`
4. Buka **Discover** dan pilih data view `products`
5. Coba query KQL:
   - `name : "*Sneakers*"`
   - `category_name : "Tas" and price >= 100000 and price <= 500000`
6. (Opsional) Buat dashboard dari visualisasi:
   - Top category (Terms on `category_name`)
   - Price histogram (Histogram on `price`)
   - Low stock table (`stock_quantity <= 20`)

Playbook level mid-level ada di `docs/kibana-midlevel-playbook.md`.

### Ingest Performance Profiling

Gunakan script berikut untuk profiling sederhana:

```bash
./scripts/05_profile_ingest.sh 300
```

Output mencakup:
- DB write duration (ms)
- End-to-end CDC propagation time ke Elasticsearch (ms)
- Approx events/sec
- Snapshot status sink connector

Best-practice detail ada di `docs/cdc-ingest-best-practices.md`.

## Troubleshooting

- `kafka-connect` belum ready: tunggu beberapa detik lalu ulangi script registrasi.
- `products` count tetap 0: cek status source connector dan pastikan `03_seed_data.sh` berhasil.
- Kibana belum menampilkan data: buat Data View `products` lalu buka Discover.
- Error `relation "categories/products" does not exist`: jalankan ulang `./scripts/03_seed_data.sh 1000` karena script sekarang auto-bootstrap schema idempotent.
- Error FK saat delete produk demo: jalankan ulang `./scripts/04_demo_changes.sh` (script sudah delete `stock` dulu), dan schema sekarang mengarah ke `ON DELETE CASCADE`.
- Sink connector gagal class-not-found: rebuild service `kafka-connect` (`podman compose build kafka-connect && podman compose up -d kafka-connect`).
