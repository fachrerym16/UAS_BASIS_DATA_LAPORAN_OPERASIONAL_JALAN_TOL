-- 04_views.sql : view sederhana (updatable + WITH CHECK OPTION), join, agregat, dan view hanya-baca
SET search_path TO tol, public;

-- security_invoker = true: view tunduk pada hak dan RLS pengguna yang memanggil (bukan pemilik view).

-- 1) View sederhana untuk Staff Officer: laporan yang masih berjalan di lapangan.
--    Satu tabel tanpa agregasi -> auto-updatable; WITH CHECK OPTION mencegah baris keluar dari view.
CREATE OR REPLACE VIEW v_laporan_aktif WITH (security_invoker = true) AS
  SELECT id_laporan, id_pengguna_pelapor, id_kategori, waktu_lapor, lokasi_km, lokasi_jalur,
         uraian_kejadian, status_laporan, waktu_tiba_tkp
    FROM laporan_kejadian
   WHERE status_laporan IN ('baru','menuju_tkp','ditangani')
  WITH CASCADED CHECK OPTION;

-- 2) View join untuk dashboard monitoring: laporan lengkap dengan nama dan unit penanganan.
CREATE OR REPLACE VIEW v_detail_laporan WITH (security_invoker = true) AS
  SELECT l.id_laporan, l.waktu_lapor, k.nama_kategori, k.sub_kendala, l.lokasi_km, l.lokasi_jalur,
         p.nama_lengkap AS pelapor,
         (SELECT string_agg(u.kode_unit, ', ' ORDER BY pl.peran_unit DESC, u.kode_unit)
            FROM penanganan_laporan pl JOIN unit_petugas u USING (id_unit)
           WHERE pl.id_laporan = l.id_laporan) AS unit_penanganan,
         l.respon_time_menit, l.durasi_penanganan_menit, l.status_laporan
    FROM laporan_kejadian l
    JOIN kategori_kejadian k ON k.id_kategori = l.id_kategori
    JOIN pengguna p ON p.id_pengguna = l.id_pengguna_pelapor;

-- 3) View agregat untuk Manager: rekap bulanan per kategori (pengganti rekap Excel bulanan).
CREATE OR REPLACE VIEW v_rekap_bulanan AS
  SELECT to_char(l.waktu_lapor, 'YYYY-MM') AS bulan, k.nama_kategori,
         COUNT(*) AS jumlah_laporan,
         ROUND(AVG(l.respon_time_menit), 2) AS rata_respon_menit,
         ROUND(AVG(l.durasi_penanganan_menit), 2) AS rata_durasi_menit
    FROM laporan_kejadian l JOIN kategori_kejadian k USING (id_kategori)
   WHERE l.status_laporan <> 'ditolak'
   GROUP BY to_char(l.waktu_lapor, 'YYYY-MM'), k.nama_kategori;

-- 4) View hanya-baca untuk akun laporan (tanpa data pribadi).
--    PostgreSQL tidak punya WITH READ ONLY; padanannya: view tidak updatable (DISTINCT/agregat)
--    ditambah hak SELECT saja pada 08_keamanan.sql. security_barrier mencegah kebocoran lewat fungsi.
CREATE OR REPLACE VIEW v_kinerja_unit_readonly WITH (security_barrier = true) AS
  SELECT DISTINCT u.kode_unit, u.jenis_unit,
         COUNT(*) OVER (PARTITION BY u.id_unit) AS jumlah_penanganan,
         ROUND(AVG(l.respon_time_menit) OVER (PARTITION BY u.id_unit), 2) AS rata_respon_menit
    FROM unit_petugas u
    JOIN penanganan_laporan pl ON pl.id_unit = u.id_unit AND pl.peran_unit = 'utama'
    JOIN laporan_kejadian l ON l.id_laporan = pl.id_laporan
   WHERE l.respon_time_menit IS NOT NULL;
