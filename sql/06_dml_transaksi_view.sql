-- 06_dml_transaksi_view.sql : DML aman, COMMIT/ROLLBACK/SAVEPOINT, transaksi gagal, dan uji VIEW
-- Jalankan pada hasil install.sql yang baru. Skrip ini mengubah data; pasang ulang untuk reset.
-- Satu langkah (T3) SENGAJA gagal untuk membuktikan atomisitas; jangan aktifkan ON_ERROR_STOP.
SET search_path TO tol, public;

-- ===== D1. INSERT, UPDATE, DELETE aman dengan verifikasi =====
SELECT 'D1 sebelum' AS tahap, COUNT(*) AS jumlah_kategori FROM kategori_kejadian;
INSERT INTO kategori_kejadian (nama_kategori, sub_kendala) VALUES ('gangguan_lain', 'kabut asap')
RETURNING id_kategori, nama_kategori, sub_kendala;
UPDATE kategori_kejadian SET sub_kendala = 'asap kebakaran lahan'
 WHERE nama_kategori = 'gangguan_lain' AND sub_kendala = 'kabut asap'
RETURNING id_kategori, sub_kendala;
-- DELETE aman: cek dulu baris yang akan terhapus dan pastikan tidak dirujuk laporan
SELECT k.id_kategori, k.sub_kendala,
       (SELECT COUNT(*) FROM laporan_kejadian l WHERE l.id_kategori = k.id_kategori) AS dirujuk
  FROM kategori_kejadian k WHERE sub_kendala = 'asap kebakaran lahan';
DELETE FROM kategori_kejadian WHERE sub_kendala = 'asap kebakaran lahan' RETURNING id_kategori;
SELECT 'D1 sesudah' AS tahap, COUNT(*) AS jumlah_kategori FROM kategori_kejadian;

-- ===== T1. COMMIT: penugasan unit dan berangkat ke TKP sebagai satu unit kerja =====
SELECT 'T1 sebelum' AS tahap, l.id_laporan, l.status_laporan, u.kode_unit, u.status_unit
  FROM laporan_kejadian l, unit_petugas u WHERE l.id_laporan = 40 AND u.kode_unit = '212';
BEGIN;
SELECT fn_tugaskan_unit(40, '212', 'utama', 'Bayu Pratama') AS hasil;
SELECT fn_ubah_status(40, 'menuju_tkp', 2, 'Unit 212 berangkat');
COMMIT;
SELECT 'T1 sesudah COMMIT' AS tahap, l.id_laporan, l.status_laporan, u.kode_unit, u.status_unit
  FROM laporan_kejadian l, unit_petugas u WHERE l.id_laporan = 40 AND u.kode_unit = '212';
SELECT id_laporan, status_lama, status_baru, id_pengguna_pengubah, catatan
  FROM riwayat_status WHERE id_laporan = 40 ORDER BY id_riwayat;

-- ===== T2. ROLLBACK manual: laporan dibatalkan sebelum disimpan =====
SELECT 'T2 sebelum' AS tahap, COUNT(*) AS jumlah_laporan FROM laporan_kejadian;
BEGIN;
SELECT fn_buat_laporan(1, 3::SMALLINT, '2026-12-17 07:30', '21+300', 'A', 'Ban pecah (uji rollback)') AS id_baru;
SELECT 'T2 di dalam transaksi' AS tahap, COUNT(*) AS jumlah_laporan FROM laporan_kejadian;
ROLLBACK;
SELECT 'T2 setelah ROLLBACK' AS tahap, COUNT(*) AS jumlah_laporan FROM laporan_kejadian;

-- ===== T3. Transaksi gagal: satu langkah gagal -> seluruh transaksi dibatalkan =====
SELECT 'T3 sebelum' AS tahap, (SELECT COUNT(*) FROM laporan_kejadian) AS laporan,
       (SELECT COUNT(*) FROM penanganan_laporan) AS penanganan;
BEGIN;
SELECT fn_buat_laporan(1, 4::SMALLINT, '2026-12-17 07:45', '30+100', 'B', 'Mesin mati (uji transaksi gagal)') AS id_baru;
SELECT fn_tugaskan_unit(currval(pg_get_serial_sequence('tol.laporan_kejadian','id_laporan'))::INT,
                        'G04', 'utama', 'Petugas uji');   -- G04 nonaktif -> ERROR
SELECT 'perintah ini diabaikan karena transaksi sudah gagal';
ROLLBACK;
SELECT 'T3 sesudah ROLLBACK' AS tahap, (SELECT COUNT(*) FROM laporan_kejadian) AS laporan,
       (SELECT COUNT(*) FROM penanganan_laporan) AS penanganan;

-- ===== T4. SAVEPOINT: batalkan sebagian langkah saja =====
SELECT 'T4 sebelum' AS tahap, id_laporan, uraian_kejadian,
       (SELECT COUNT(*) FROM penanganan_laporan p WHERE p.id_laporan = 39) AS jumlah_unit
  FROM laporan_kejadian WHERE id_laporan = 39;
BEGIN;
UPDATE laporan_kejadian SET uraian_kejadian = uraian_kejadian || ' (dicek staff)' WHERE id_laporan = 39;
SAVEPOINT sp_setelah_uraian;
SELECT fn_tugaskan_unit(39, 'R01', 'pendukung', 'Deni Kurniawan') AS hasil;
SELECT 'T4 sebelum ROLLBACK TO' AS tahap, COUNT(*) AS jumlah_unit FROM penanganan_laporan WHERE id_laporan = 39;
ROLLBACK TO SAVEPOINT sp_setelah_uraian;   -- penugasan R01 batal, perubahan uraian tetap
COMMIT;
SELECT 'T4 sesudah' AS tahap, id_laporan, uraian_kejadian,
       (SELECT COUNT(*) FROM penanganan_laporan p WHERE p.id_laporan = 39) AS jumlah_unit
  FROM laporan_kejadian WHERE id_laporan = 39;

-- ===== V1. UPDATE melalui view sederhana (updatable) =====
UPDATE v_laporan_aktif SET uraian_kejadian = 'Mesin mati, kendaraan di bahu jalan' WHERE id_laporan = 38;
SELECT id_laporan, uraian_kejadian FROM laporan_kejadian WHERE id_laporan = 38;

-- ===== V2. Pemanfaatan view join dan view agregat =====
SELECT * FROM v_detail_laporan WHERE status_laporan <> 'selesai' ORDER BY id_laporan;
SELECT * FROM v_rekap_bulanan WHERE bulan = '2026-11' ORDER BY nama_kategori;
SELECT * FROM v_kinerja_unit_readonly ORDER BY kode_unit;

-- ===== V3. CREATE lalu DROP VIEW; tabel dasar tetap utuh =====
CREATE VIEW v_sementara AS SELECT kode_unit FROM unit_petugas;
SELECT table_name FROM information_schema.views WHERE table_schema = 'tol' ORDER BY 1;
DROP VIEW v_sementara;
SELECT table_name FROM information_schema.views WHERE table_schema = 'tol' ORDER BY 1;
SELECT COUNT(*) AS unit_tetap FROM unit_petugas;
-- Uji penolakan WITH CHECK OPTION, view agregat, dan view hanya-baca ada pada test case VW-02..VW-05.
