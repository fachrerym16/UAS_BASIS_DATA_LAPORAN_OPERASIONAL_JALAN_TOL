# D08 – Index, Execution Plan, dan Analisis Before–After

## 19. Design Review dan Optimasi

Review normalisasi ada di bagian 14. PostgreSQL tidak membuat indeks otomatis untuk kolom FK, sehingga indeks FK dibuat di 01_ddl.sql. Benchmark memakai schema terpisah `tol_perf` berisi 200.000 laporan dan 266.666 baris penanganan sintetis; baseline tetap memiliki indeks FK id_kategori dan PK agar perbandingan adil. Paralelisme dimatikan agar plan stabil.

| Query                    | Indeks                                                                  | Plan sebelum                    | Plan sesudah                              | Buffer        | Waktu            | Hasil sama                 |
|--------------------------|-------------------------------------------------------------------------|---------------------------------|-------------------------------------------|---------------|------------------|----------------------------|
| Q-A antrean approval     | ix_laporan_status_waktu (status, waktu_lapor)                           | Seq Scan, 198.499 baris dibuang | Index Scan, 1.501 baris                   | 2.858 → 1.513 | 25,19 → 1,55 ms  | Ya (md5 identik)           |
| Q-B rekap sebulan        | ix_laporan_waktu_rekap (waktu_lapor) INCLUDE (kategori, respon, durasi) | Seq Scan, 193.623 baris dibuang | Index Only Scan, 6.377 baris              | 2.858 → 126   | 21,97 → 3,64 ms  | Ya (md5 identik)           |
| Q-C kinerja unit sebulan | ix_penanganan_unit (id_unit, peran_unit)                                | Hash Join dua Seq Scan          | Hash Join: Bitmap Index Scan + Index Scan | 4.300 → 1.235 | 52,23 → 15,06 ms | Ya (797 baris, rata 27,00) |

Waktu berasal dari satu kali `EXPLAIN (ANALYZE, BUFFERS)` dan akan berbeda di mesin lain atau di Supabase; jumlah buffer lebih stabil sebagai pembanding. Pada Q-B, *Heap Fetches* masih 6.377 karena visibility map belum diperbarui (skrip tidak memakai VACUUM agar bisa dijalankan di SQL Editor); setelah autovacuum berjalan, index-only scan tidak perlu membaca heap. Biaya tambahan indeks pada INSERT/UPDATE tidak diukur; untuk volume puluhan laporan per hari biaya ini kecil. Baris plan ada di Lampiran C.

## Lampiran C. Output EXPLAIN (ANALYZE, BUFFERS)

Baris plan dari 07b_benchmark_explain.sql (200.000 laporan sintetis). Baris “hasil” adalah sidik md5/jumlah untuk membuktikan hasil query sama sebelum dan sesudah indeks.

```text
 === SEBELUM INDEKS ===
 --- Q-A antrean approval lama
 Seq Scan on laporan_kejadian (actual time=0.022..25.073 rows=1501 loops=1)
   Filter: ((waktu_lapor < '2024-01-01 00:00:00'::timestamp without time zone) AND ((status_laporan)::text = 'menunggu_approval'::text))
   Rows Removed by Filter: 198499
   Buffers: shared hit=2858
   Buffers: shared hit=14
 Planning Time: 0.117 ms
 Execution Time: 25.191 ms
 Q-A hasil |  1501 | bb0d155fcca2af0edb4436a0472ec67d
 --- Q-B rekap satu bulan per kategori
 HashAggregate (actual time=21.904..21.921 rows=9 loops=1)
   Buffers: shared hit=2858
   ->  Seq Scan on laporan_kejadian (actual time=15.804..19.984 rows=6377 loops=1)
         Filter: ((waktu_lapor >= '2024-03-01 00:00:00'::timestamp without time zone) AND (waktu_lapor < '2024-04-01 00:00:00'::timestamp without time zone))
         Rows Removed by Filter: 193623
         Buffers: shared hit=2858
   Buffers: shared hit=15
 Planning Time: 0.174 ms
 Execution Time: 21.968 ms
 Q-B hasil | 58ffa093cdb74e025b1437239a3b2163
 --- Q-C kinerja satu unit dalam sebulan
 Aggregate (actual time=52.173..52.178 rows=1 loops=1)
   Buffers: shared hit=4300
   ->  Hash Join (actual time=42.031..52.030 rows=797 loops=1)
         Buffers: shared hit=4300
         ->  Seq Scan on penanganan_laporan pl (actual time=0.011..24.107 rows=25000 loops=1)
               Filter: ((id_unit = 7) AND ((peran_unit)::text = 'utama'::text))
               Rows Removed by Filter: 241666
               Buffers: shared hit=1442
               Buffers: shared hit=2858
               ->  Seq Scan on laporan_kejadian l (actual time=15.538..20.050 rows=6377 loops=1)
                     Filter: ((waktu_lapor >= '2024-03-01 00:00:00'::timestamp without time zone) AND (waktu_lapor < '2024-04-01 00:00:00'::timestamp without time zone))
                     Rows Removed by Filter: 193623
                     Buffers: shared hit=2858
   Buffers: shared hit=39
 Planning Time: 0.532 ms
 Execution Time: 52.229 ms
 Q-C hasil |   797 | 27.00
 === SESUDAH INDEKS ===
 --- Q-A antrean approval lama
 Index Scan using ix_laporan_status_waktu on laporan_kejadian (actual time=0.039..1.460 rows=1501 loops=1)
   Index Cond: (((status_laporan)::text = 'menunggu_approval'::text) AND (waktu_lapor < '2024-01-01 00:00:00'::timestamp without time zone))
   Buffers: shared hit=1501 read=12
   Buffers: shared hit=17 read=2
 Planning Time: 0.221 ms
 Execution Time: 1.553 ms
 Q-A hasil |  1501 | bb0d155fcca2af0edb4436a0472ec67d
 --- Q-B rekap satu bulan per kategori
 HashAggregate (actual time=3.601..3.610 rows=9 loops=1)
   Buffers: shared hit=92 read=34
   ->  Index Only Scan using ix_laporan_waktu_rekap on laporan_kejadian (actual time=0.044..1.934 rows=6377 loops=1)
         Index Cond: ((waktu_lapor >= '2024-03-01 00:00:00'::timestamp without time zone) AND (waktu_lapor < '2024-04-01 00:00:00'::timestamp without time zone))
         Heap Fetches: 6377
         Buffers: shared hit=92 read=34
   Buffers: shared hit=15
 Planning Time: 0.127 ms
 Execution Time: 3.639 ms
 Q-B hasil | 58ffa093cdb74e025b1437239a3b2163
 --- Q-C kinerja satu unit dalam sebulan
 Aggregate (actual time=14.997..15.002 rows=1 loops=1)
   Buffers: shared hit=1211 read=24
   ->  Hash Join (actual time=12.956..14.880 rows=797 loops=1)
         Buffers: shared hit=1211 read=24
         ->  Bitmap Heap Scan on penanganan_laporan pl (actual time=0.946..6.907 rows=25000 loops=1)
               Recheck Cond: ((id_unit = 7) AND ((peran_unit)::text = 'utama'::text))
               Buffers: shared hit=1085 read=24
               ->  Bitmap Index Scan on ix_penanganan_unit (actual time=0.806..0.807 rows=25000 loops=1)
                     Index Cond: ((id_unit = 7) AND ((peran_unit)::text = 'utama'::text))
                     Buffers: shared hit=3 read=24
               Buffers: shared hit=126
               ->  Index Scan using ix_laporan_waktu_rekap on laporan_kejadian l (actual time=0.029..1.609 rows=6377 loops=1)
                     Index Cond: ((waktu_lapor >= '2024-03-01 00:00:00'::timestamp without time zone) AND (waktu_lapor < '2024-04-01 00:00:00'::timestamp without time zone))
                     Buffers: shared hit=126
   Buffers: shared hit=29 read=1
 Planning Time: 0.610 ms
 Execution Time: 15.061 ms
 Q-C hasil |   797 | 27.00
```
