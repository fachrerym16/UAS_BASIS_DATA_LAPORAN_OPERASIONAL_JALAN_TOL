-- 07_index_optimasi.sql : indeks untuk query penting pada database utama
-- Dasar pemilihan: hasil EXPLAIN (ANALYZE, BUFFERS) pada 07b_benchmark_explain.sql
SET search_path TO tol, public;

-- Q-A: antrean approval (status + rentang waktu) -> dipakai BQ04 dan dashboard supervisor
CREATE INDEX ix_laporan_status_waktu ON laporan_kejadian (status_laporan, waktu_lapor);

-- Q-B: rekap periodik per rentang tanggal; INCLUDE membuat index-only scan untuk kolom rekap
CREATE INDEX ix_laporan_waktu_rekap ON laporan_kejadian (waktu_lapor)
  INCLUDE (id_kategori, respon_time_menit, durasi_penanganan_menit);

-- Q-C: kinerja per unit; PK (id_laporan, id_unit) tidak membantu pencarian berdasarkan id_unit saja
CREATE INDEX ix_penanganan_unit ON penanganan_laporan (id_unit, peran_unit);

ANALYZE laporan_kejadian;
ANALYZE penanganan_laporan;
