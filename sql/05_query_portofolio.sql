-- 05_query_portofolio.sql : pertanyaan bisnis (hanya SELECT)
SET search_path TO tol, public;

-- BQ01 Berapa rata-rata respon time dan durasi penanganan per bulan dan kategori? (JOIN + GROUP BY)
SELECT to_char(l.waktu_lapor,'YYYY-MM') AS bulan, k.nama_kategori, COUNT(*) AS jumlah,
       ROUND(AVG(l.respon_time_menit),2) AS rata_respon, ROUND(AVG(l.durasi_penanganan_menit),2) AS rata_durasi
  FROM laporan_kejadian l JOIN kategori_kejadian k USING (id_kategori)
 WHERE l.status_laporan = 'selesai'
 GROUP BY 1, 2 ORDER BY 1, 2;

-- BQ02 Berapa jumlah kejadian per jalur dan kategori pada triwulan IV 2026? (filter + GROUP BY)
SELECT l.lokasi_jalur, k.nama_kategori, COUNT(*) AS jumlah
  FROM laporan_kejadian l JOIN kategori_kejadian k USING (id_kategori)
 WHERE l.waktu_lapor >= '2026-10-01' AND l.waktu_lapor < '2027-01-01'
 GROUP BY l.lokasi_jalur, k.nama_kategori ORDER BY l.lokasi_jalur, jumlah DESC;

-- BQ03 Unit mana yang menangani minimal 5 kejadian sebagai unit utama, dan berapa rata-rata durasinya?
--      (JOIN tiga tabel + GROUP BY + HAVING)
SELECT u.kode_unit, u.jenis_unit, COUNT(*) AS jumlah_penanganan,
       ROUND(AVG(l.respon_time_menit),2) AS rata_respon, ROUND(AVG(l.durasi_penanganan_menit),2) AS rata_durasi
  FROM penanganan_laporan pl
  JOIN unit_petugas u ON u.id_unit = pl.id_unit
  JOIN laporan_kejadian l ON l.id_laporan = pl.id_laporan
 WHERE pl.peran_unit = 'utama' AND l.durasi_penanganan_menit IS NOT NULL
 GROUP BY u.id_unit, u.kode_unit, u.jenis_unit
HAVING COUNT(*) >= 5
 ORDER BY jumlah_penanganan DESC, u.kode_unit;

-- BQ04 Laporan mana yang tertahan di approval lebih dari 24 jam per 17 Desember 2026 08:00?
SELECT d.id_laporan, d.status_laporan, d.menunggu_sejak, d.lama_jam, v.pelapor, v.unit_penanganan
  FROM fn_laporan_tertunda('2026-12-17 08:00', 24) d
  JOIN v_detail_laporan v USING (id_laporan)
 ORDER BY d.lama_jam DESC;

-- BQ05 Segmen KM (per 5 km) mana yang paling sering terjadi kejadian? (GROUP BY + HAVING)
SELECT (split_part(lokasi_km,'+',1)::INT / 5) * 5 AS km_awal,
       (split_part(lokasi_km,'+',1)::INT / 5) * 5 + 5 AS km_akhir,
       COUNT(*) AS jumlah,
       string_agg(DISTINCT lokasi_jalur, '/') AS jalur
  FROM laporan_kejadian
 GROUP BY 1, 2
HAVING COUNT(*) >= 4
 ORDER BY jumlah DESC, km_awal;

-- BQ06 Bagaimana distribusi golongan kendaraan yang terlibat per kategori? (JOIN + GROUP BY)
SELECT k.nama_kategori, kt.golongan, COUNT(*) AS jumlah_kendaraan
  FROM kendaraan_terlibat kt
  JOIN laporan_kejadian l ON l.id_laporan = kt.id_laporan
  JOIN kategori_kejadian k ON k.id_kategori = l.id_kategori
 GROUP BY k.nama_kategori, kt.golongan ORDER BY k.nama_kategori, kt.golongan;

-- BQ07 Berapa persen keputusan tahap 1 yang ditolak oleh tiap supervisor? (agregasi bersyarat)
SELECT p.nama_lengkap AS supervisor, COUNT(*) AS jumlah_keputusan,
       COUNT(*) FILTER (WHERE a.keputusan = 'ditolak') AS ditolak,
       ROUND(100.0 * COUNT(*) FILTER (WHERE a.keputusan = 'ditolak') / COUNT(*), 1) AS persen_ditolak
  FROM approval a JOIN pengguna p ON p.id_pengguna = a.id_pengguna_penyetuju
 WHERE a.tahap = 1
 GROUP BY p.id_pengguna, p.nama_lengkap ORDER BY p.nama_lengkap;

-- BQ08 Laporan mana yang respon time-nya di atas rata-rata kategorinya? (correlated subquery)
SELECT l.id_laporan, k.nama_kategori, l.lokasi_km, l.respon_time_menit,
       (SELECT ROUND(AVG(l2.respon_time_menit),2) FROM laporan_kejadian l2
         WHERE l2.id_kategori IN (SELECT id_kategori FROM kategori_kejadian
                                   WHERE nama_kategori = k.nama_kategori)) AS rata_kategori
  FROM laporan_kejadian l JOIN kategori_kejadian k USING (id_kategori)
 WHERE l.respon_time_menit > (SELECT AVG(l2.respon_time_menit) FROM laporan_kejadian l2
                               JOIN kategori_kejadian k2 USING (id_kategori)
                              WHERE k2.nama_kategori = k.nama_kategori)
 ORDER BY k.nama_kategori, l.respon_time_menit DESC;

-- BQ09 Unit mana yang belum pernah ditugaskan? (subquery NOT EXISTS)
SELECT u.kode_unit, u.jenis_unit, u.status_unit
  FROM unit_petugas u
 WHERE NOT EXISTS (SELECT 1 FROM penanganan_laporan pl WHERE pl.id_unit = u.id_unit)
 ORDER BY u.kode_unit;

-- BQ10 Berapa rata-rata lama laporan berada di tiap status? (window function LEAD pada riwayat)
SELECT status_baru AS status, COUNT(*) AS jumlah,
       ROUND(AVG(EXTRACT(EPOCH FROM (berikut - waktu_perubahan)) / 60.0), 1) AS rata_menit
  FROM (SELECT status_baru, waktu_perubahan,
               LEAD(waktu_perubahan) OVER (PARTITION BY id_laporan ORDER BY waktu_perubahan, id_riwayat) AS berikut
          FROM riwayat_status) t
 WHERE berikut IS NOT NULL
 GROUP BY status_baru
 ORDER BY MIN(array_position(ARRAY['baru','menuju_tkp','ditangani','menunggu_approval','disetujui_supervisor'], status_baru));
