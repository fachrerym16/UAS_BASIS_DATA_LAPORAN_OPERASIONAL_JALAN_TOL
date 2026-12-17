-- 07b_benchmark_explain.sql : perbandingan execution plan sebelum-sesudah indeks
-- Memakai schema terpisah tol_perf (data sintetis 200.000 laporan); data uji utama tidak tersentuh.
-- Blok pengukuran ditulis dua kali (sebelum dan sesudah) agar bisa dijalankan di SQL Editor Supabase.
DROP SCHEMA IF EXISTS tol_perf CASCADE;
CREATE SCHEMA tol_perf;
SET search_path TO tol_perf, public;
-- paralelisme dimatikan agar plan stabil dan mudah dibandingkan
SET max_parallel_workers_per_gather = 0;

CREATE TABLE laporan_kejadian (
  id_laporan INTEGER PRIMARY KEY, id_pengguna_pelapor INTEGER NOT NULL, id_kategori SMALLINT NOT NULL,
  waktu_lapor TIMESTAMP(0) NOT NULL, lokasi_km VARCHAR(7) NOT NULL, lokasi_jalur CHAR(1) NOT NULL,
  uraian_kejadian TEXT NOT NULL, status_laporan VARCHAR(25) NOT NULL,
  waktu_tiba_tkp TIMESTAMP(0), waktu_selesai TIMESTAMP(0),
  respon_time_menit NUMERIC(8,2) GENERATED ALWAYS AS (ROUND(EXTRACT(EPOCH FROM (waktu_tiba_tkp - waktu_lapor))/60.0,2)) STORED,
  durasi_penanganan_menit NUMERIC(8,2) GENERATED ALWAYS AS (ROUND(EXTRACT(EPOCH FROM (waktu_selesai - waktu_tiba_tkp))/60.0,2)) STORED);
CREATE TABLE penanganan_laporan (
  id_laporan INTEGER NOT NULL, id_unit SMALLINT NOT NULL, peran_unit VARCHAR(10) NOT NULL,
  PRIMARY KEY (id_laporan, id_unit));
-- baseline adil: indeks FK yang memang ada di skema utama tetap dipasang
CREATE INDEX ix_perf_laporan_kategori ON laporan_kejadian (id_kategori);

INSERT INTO laporan_kejadian (id_laporan,id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,
                              uraian_kejadian,status_laporan,waktu_tiba_tkp,waktu_selesai)
SELECT n, 1 + n % 4, 1 + n % 9,
       TIMESTAMP '2022-01-01' + (n * INTERVAL '7 minutes'),
       (n % 40) || '+' || lpad(((n % 10) * 100)::text, 3, '0'), CASE WHEN n % 2 = 0 THEN 'A' ELSE 'B' END,
       'sintetis',
       CASE WHEN n % 100 = 0 THEN 'menunggu_approval' WHEN n % 100 = 1 THEN 'disetujui_supervisor' ELSE 'selesai' END,
       TIMESTAMP '2022-01-01' + (n * INTERVAL '7 minutes') + ((5 + n % 40) * INTERVAL '1 minute'),
       TIMESTAMP '2022-01-01' + (n * INTERVAL '7 minutes') + ((5 + n % 40 + 15 + n % 70) * INTERVAL '1 minute')
  FROM generate_series(1, 200000) AS n;
INSERT INTO penanganan_laporan SELECT n, 1 + n % 8, 'utama' FROM generate_series(1, 200000) n;
INSERT INTO penanganan_laporan SELECT n, 1 + (n + 3) % 8, 'pendukung' FROM generate_series(1, 200000) n WHERE n % 3 = 0;
ANALYZE laporan_kejadian;
ANALYZE penanganan_laporan;
SELECT (SELECT COUNT(*) FROM laporan_kejadian) AS laporan, (SELECT COUNT(*) FROM penanganan_laporan) AS penanganan;

SELECT '=== SEBELUM INDEKS ===' AS info;

SELECT '--- Q-A antrean approval lama' AS query_uji;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING ON, SUMMARY ON)
SELECT id_laporan, waktu_lapor FROM laporan_kejadian
 WHERE status_laporan = 'menunggu_approval' AND waktu_lapor < '2024-01-01';
SELECT 'Q-A hasil' AS cek, COUNT(*) AS baris, md5(string_agg(id_laporan::text, ',' ORDER BY id_laporan)) AS sidik
  FROM laporan_kejadian WHERE status_laporan = 'menunggu_approval' AND waktu_lapor < '2024-01-01';

SELECT '--- Q-B rekap satu bulan per kategori' AS query_uji;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING ON, SUMMARY ON)
SELECT id_kategori, COUNT(*), ROUND(AVG(respon_time_menit),2), ROUND(AVG(durasi_penanganan_menit),2)
  FROM laporan_kejadian WHERE waktu_lapor >= '2024-03-01' AND waktu_lapor < '2024-04-01'
 GROUP BY id_kategori;
SELECT 'Q-B hasil' AS cek, md5(string_agg(concat_ws('|',id_kategori,n,r,d), ',' ORDER BY id_kategori)) AS sidik
  FROM (SELECT id_kategori, COUNT(*) n, ROUND(AVG(respon_time_menit),2) r, ROUND(AVG(durasi_penanganan_menit),2) d
          FROM laporan_kejadian WHERE waktu_lapor >= '2024-03-01' AND waktu_lapor < '2024-04-01'
         GROUP BY id_kategori) x;

SELECT '--- Q-C kinerja satu unit dalam sebulan' AS query_uji;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING ON, SUMMARY ON)
SELECT COUNT(*), ROUND(AVG(l.respon_time_menit),2)
  FROM penanganan_laporan pl JOIN laporan_kejadian l ON l.id_laporan = pl.id_laporan
 WHERE pl.id_unit = 7 AND pl.peran_unit = 'utama'
   AND l.waktu_lapor >= '2024-03-01' AND l.waktu_lapor < '2024-04-01';
SELECT 'Q-C hasil' AS cek, COUNT(*) AS baris, ROUND(AVG(l.respon_time_menit),2) AS rata
  FROM penanganan_laporan pl JOIN laporan_kejadian l ON l.id_laporan = pl.id_laporan
 WHERE pl.id_unit = 7 AND pl.peran_unit = 'utama'
   AND l.waktu_lapor >= '2024-03-01' AND l.waktu_lapor < '2024-04-01';

CREATE INDEX ix_laporan_status_waktu ON laporan_kejadian (status_laporan, waktu_lapor);
CREATE INDEX ix_laporan_waktu_rekap ON laporan_kejadian (waktu_lapor)
  INCLUDE (id_kategori, respon_time_menit, durasi_penanganan_menit);
CREATE INDEX ix_penanganan_unit ON penanganan_laporan (id_unit, peran_unit);
ANALYZE laporan_kejadian;
ANALYZE penanganan_laporan;

SELECT '=== SESUDAH INDEKS ===' AS info;

SELECT '--- Q-A antrean approval lama' AS query_uji;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING ON, SUMMARY ON)
SELECT id_laporan, waktu_lapor FROM laporan_kejadian
 WHERE status_laporan = 'menunggu_approval' AND waktu_lapor < '2024-01-01';
SELECT 'Q-A hasil' AS cek, COUNT(*) AS baris, md5(string_agg(id_laporan::text, ',' ORDER BY id_laporan)) AS sidik
  FROM laporan_kejadian WHERE status_laporan = 'menunggu_approval' AND waktu_lapor < '2024-01-01';

SELECT '--- Q-B rekap satu bulan per kategori' AS query_uji;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING ON, SUMMARY ON)
SELECT id_kategori, COUNT(*), ROUND(AVG(respon_time_menit),2), ROUND(AVG(durasi_penanganan_menit),2)
  FROM laporan_kejadian WHERE waktu_lapor >= '2024-03-01' AND waktu_lapor < '2024-04-01'
 GROUP BY id_kategori;
SELECT 'Q-B hasil' AS cek, md5(string_agg(concat_ws('|',id_kategori,n,r,d), ',' ORDER BY id_kategori)) AS sidik
  FROM (SELECT id_kategori, COUNT(*) n, ROUND(AVG(respon_time_menit),2) r, ROUND(AVG(durasi_penanganan_menit),2) d
          FROM laporan_kejadian WHERE waktu_lapor >= '2024-03-01' AND waktu_lapor < '2024-04-01'
         GROUP BY id_kategori) x;

SELECT '--- Q-C kinerja satu unit dalam sebulan' AS query_uji;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING ON, SUMMARY ON)
SELECT COUNT(*), ROUND(AVG(l.respon_time_menit),2)
  FROM penanganan_laporan pl JOIN laporan_kejadian l ON l.id_laporan = pl.id_laporan
 WHERE pl.id_unit = 7 AND pl.peran_unit = 'utama'
   AND l.waktu_lapor >= '2024-03-01' AND l.waktu_lapor < '2024-04-01';
SELECT 'Q-C hasil' AS cek, COUNT(*) AS baris, ROUND(AVG(l.respon_time_menit),2) AS rata
  FROM penanganan_laporan pl JOIN laporan_kejadian l ON l.id_laporan = pl.id_laporan
 WHERE pl.id_unit = 7 AND pl.peran_unit = 'utama'
   AND l.waktu_lapor >= '2024-03-01' AND l.waktu_lapor < '2024-04-01';

-- Bersihkan: DROP SCHEMA tol_perf CASCADE;
