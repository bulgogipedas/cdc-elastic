# CDC Ingest Profiling Best Practices

Dokumen ini berisi best practice practical untuk mengukur performa ingest:
`PostgreSQL -> Debezium -> Kafka -> Elasticsearch`.

## 1) Profiling Baseline

Mulai dari baseline kecil agar ada angka pembanding:

```bash
./scripts/05_profile_ingest.sh 100
./scripts/05_profile_ingest.sh 300
./scripts/05_profile_ingest.sh 1000
```

Bandingkan:
- DB write time (ms)
- End-to-end time (ms)
- events/sec

Gunakan 3 run per skenario, lalu ambil median agar outlier tidak menipu.

## 2) Monitor Connector Health Saat Tes

Jangan lihat throughput tanpa status connector:

```bash
curl -s http://localhost:8083/connectors/ecommerce-postgres-source/status | python3 -m json.tool
curl -s http://localhost:8083/connectors/ecommerce-es-sink/status | python3 -m json.tool
```

Jika task restart/flapping, angka throughput tidak valid untuk capacity planning.

## 3) Minimalkan Noise Saat Benchmark

- Jalankan di mesin yang sama kondisinya (tanpa proses berat lain).
- Gunakan jumlah event yang konsisten antar run.
- Hindari rebuild container di tengah profiling.
- Pastikan connector sudah warm-up sebelum run utama.

## 4) Tuning Prioritas Pertama

Jika bottleneck ada di sink ke Elasticsearch:
- naikkan `tasks.max` untuk sink (sesuai partisi/topik),
- sesuaikan `batch.size` dan `max.in.flight.requests`,
- gunakan index mapping yang tepat (hindari field text berlebihan).

Jika bottleneck ada di source Debezium:
- review WAL throughput source DB,
- evaluasi ukuran transaksi aplikasi,
- cek resource CPU/memory worker Connect.

## 5) KPI Sederhana untuk Demo

Gunakan KPI berikut agar mudah dikomunikasikan:
- P50 end-to-end latency (ms)
- P95 end-to-end latency (ms)
- sustained events/sec pada 5 menit tes
- error rate connector tasks

## 6) Failure Drill yang Disarankan

Lakukan simulasi singkat:
- matikan `elasticsearch` 30-60 detik,
- hidupkan kembali,
- verifikasi sink resume dari offset tanpa kehilangan data.

Ini membuktikan value Kafka sebagai durable event backbone.
