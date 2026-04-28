# Kibana Playbook (Mid-level Data Engineer)

Playbook ini bantu kamu menampilkan kemampuan data engineering di layer konsumsi data CDC
tanpa mengubah tujuan inti pipeline.

## Tujuan Visualisasi

- Bukan mengganti CDC engine.
- Bukan OLTP reporting.
- Menunjukkan bahwa event CDC dari Postgres sudah:
  - konsisten masuk ke Elasticsearch,
  - bisa di-explore cepat di Kibana,
  - siap dipakai untuk operational monitoring.

## Setup Aset Kibana (otomatis)

Jalankan:

```bash
./scripts/07_setup_kibana_assets.sh
```

Script ini membuat:
- Data View `products` (time field: `updated_at`)
- Saved search:
  - `CDC - All Products (Latest Updates)`
  - `CDC - Low Stock (<=20)`
  - `CDC - High Value Products (>1,000,000)`

## Dashboard yang Disarankan (manual, 5-10 menit)

Di Kibana:
1. Buka **Discover**, pastikan data view `products` aktif.
2. Buat visualisasi berikut:
   - **Metric:** total dokumen (`count`)
   - **Bar chart:** terms `category_name` by count
   - **Histogram:** `price`
   - **Data table:** filter `stock_quantity <= 20`
3. Simpan ke dashboard dengan nama: `CDC E-Commerce Ops`.

## Query KQL untuk Demo Interview

- Produk baru hasil insert demo:
  - `sku : "DEMO-*"`
- Produk kategori tas dengan harga menengah:
  - `category_name : "Tas" and price >= 100000 and price <= 500000`
- Kandidat restock:
  - `stock_quantity <= 20`
- Aktivitas update terbaru:
  - `updated_at >= now-15m`

## Narasi Mid-level yang Bisa Dipakai

- CDC read path: `Postgres WAL -> Debezium -> Kafka -> Elasticsearch`.
- Consumer decoupling: sink dapat di-replay dari Kafka offsets.
- Operability: saved search di Kibana memvalidasi freshness (`updated_at`) dan quality (`stock_quantity`, `category_name`).
- Reliability drill: jalankan `./scripts/04_demo_changes.sh`, lihat perubahan dalam hitungan detik di Discover.
