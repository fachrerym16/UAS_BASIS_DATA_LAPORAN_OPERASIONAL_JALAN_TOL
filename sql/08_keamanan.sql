-- 08_keamanan.sql : role, akun uji, GRANT least privilege, dan Row Level Security
-- Jalankan sebagai pemilik skema (postgres) SETELAH install.sql.
-- PENTING: ganti GANTI_PASSWORD_* dengan password lab Anda sendiri; jangan dipublikasikan.
SET search_path TO tol, public;

-- Role PostgreSQL berlaku untuk seluruh server (lintas database), sehingga tidak di-DROP:
-- role dibuat bila belum ada; hak lama ikut terhapus ketika schema tol dibuat ulang oleh install.sql.
DO $$
DECLARE r TEXT;
BEGIN
  FOREACH r IN ARRAY ARRAY['role_tol_petugas','role_tol_staff','role_tol_supervisor','role_tol_manager','role_tol_laporan']
  LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('CREATE ROLE %I NOLOGIN', r);
    END IF;
  END LOOP;
END $$;

-- Fungsi bawaan dapat dieksekusi PUBLIC secara default -> cabut dulu (least privilege)
REVOKE ALL ON SCHEMA tol FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA tol FROM PUBLIC;
GRANT USAGE ON SCHEMA tol TO role_tol_petugas, role_tol_staff, role_tol_supervisor, role_tol_manager, role_tol_laporan;

-- Data master yang boleh dibaca semua role operasional (kolom password_hash TIDAK diberikan)
GRANT SELECT ON role, kategori_kejadian, unit_petugas TO role_tol_petugas, role_tol_staff, role_tol_supervisor, role_tol_manager;
GRANT SELECT (id_pengguna, id_role, nama_lengkap, username, unit_kerja, status_aktif) ON pengguna
  TO role_tol_petugas, role_tol_staff, role_tol_supervisor, role_tol_manager;

-- Petugas operasional: input laporan, update status lapangan, unggah foto (hanya laporan miliknya, via RLS)
GRANT SELECT, INSERT ON laporan_kejadian TO role_tol_petugas;
GRANT UPDATE (status_laporan, uraian_kejadian, waktu_tiba_tkp, waktu_selesai) ON laporan_kejadian TO role_tol_petugas;
GRANT SELECT, INSERT ON penanganan_laporan, kendaraan_terlibat, foto_dokumentasi TO role_tol_petugas;
GRANT SELECT ON riwayat_status TO role_tol_petugas;
GRANT SELECT ON v_laporan_aktif TO role_tol_petugas;
GRANT EXECUTE ON FUNCTION fn_buat_laporan(INTEGER,SMALLINT,TIMESTAMP,VARCHAR,CHAR,TEXT),
                         fn_tugaskan_unit(INTEGER,VARCHAR,VARCHAR,VARCHAR),
                         fn_ubah_status(INTEGER,VARCHAR,INTEGER,VARCHAR), fn_pengubah(INTEGER) TO role_tol_petugas;

-- Staff Officer: review, edit, hapus laporan salah input (trigger membatasi hapus = status baru), ekspor rekap
GRANT SELECT, INSERT, UPDATE, DELETE ON laporan_kejadian TO role_tol_staff;
GRANT SELECT, INSERT, UPDATE ON penanganan_laporan, kendaraan_terlibat, foto_dokumentasi TO role_tol_staff;
GRANT SELECT ON riwayat_status, approval TO role_tol_staff;
GRANT SELECT, UPDATE ON v_laporan_aktif TO role_tol_staff;
GRANT SELECT ON v_detail_laporan, v_rekap_bulanan TO role_tol_staff;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tol TO role_tol_staff;

-- Supervisor dan Manager: membaca laporan dan mencatat keputusan approval (tidak boleh UPDATE/DELETE)
GRANT SELECT ON laporan_kejadian, penanganan_laporan, kendaraan_terlibat, foto_dokumentasi, riwayat_status
  TO role_tol_supervisor, role_tol_manager;
GRANT SELECT, INSERT ON approval TO role_tol_supervisor, role_tol_manager;
GRANT SELECT ON v_detail_laporan TO role_tol_supervisor, role_tol_manager;
GRANT SELECT ON v_rekap_bulanan, v_kinerja_unit_readonly TO role_tol_manager;
GRANT EXECUTE ON FUNCTION fn_laporan_tertunda(TIMESTAMP,INTEGER), fn_pengubah(INTEGER)
  TO role_tol_supervisor, role_tol_manager;
GRANT EXECUTE ON FUNCTION fn_rekap_respon_unit(DATE,DATE,NUMERIC) TO role_tol_manager;

-- Akun laporan/dashboard publik internal: hanya view agregat tanpa data pribadi
GRANT SELECT ON v_kinerja_unit_readonly, v_rekap_bulanan TO role_tol_laporan;

-- ===== Row Level Security: petugas hanya melihat dan mengubah laporan miliknya (BR-07) =====
-- Catatan: fungsi ini sengaja SECURITY INVOKER. Bila SECURITY DEFINER, current_user di dalamnya
-- berubah menjadi pemilik fungsi sehingga pemetaan akun -> pengguna gagal (lihat Analisis Masalah).
CREATE OR REPLACE FUNCTION fn_id_pengguna_saya() RETURNS INTEGER
LANGUAGE sql STABLE SET search_path = tol, pg_temp AS $$
  SELECT id_pengguna FROM pengguna WHERE username = current_user AND status_aktif
$$;
REVOKE EXECUTE ON FUNCTION fn_id_pengguna_saya() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION fn_id_pengguna_saya() TO role_tol_petugas;

ALTER TABLE laporan_kejadian ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS p_petugas_baca ON laporan_kejadian;
DROP POLICY IF EXISTS p_petugas_tambah ON laporan_kejadian;
DROP POLICY IF EXISTS p_petugas_ubah ON laporan_kejadian;
DROP POLICY IF EXISTS p_staff_semua ON laporan_kejadian;
DROP POLICY IF EXISTS p_approver_baca ON laporan_kejadian;
CREATE POLICY p_petugas_baca ON laporan_kejadian FOR SELECT TO role_tol_petugas
  USING (id_pengguna_pelapor = fn_id_pengguna_saya());
CREATE POLICY p_petugas_tambah ON laporan_kejadian FOR INSERT TO role_tol_petugas
  WITH CHECK (id_pengguna_pelapor = fn_id_pengguna_saya());
CREATE POLICY p_petugas_ubah ON laporan_kejadian FOR UPDATE TO role_tol_petugas
  USING (id_pengguna_pelapor = fn_id_pengguna_saya())
  WITH CHECK (id_pengguna_pelapor = fn_id_pengguna_saya());
CREATE POLICY p_staff_semua ON laporan_kejadian FOR ALL TO role_tol_staff USING (true) WITH CHECK (true);
CREATE POLICY p_approver_baca ON laporan_kejadian FOR SELECT TO role_tol_supervisor, role_tol_manager
  USING (true);

-- ===== Akun login uji: nama akun = pengguna.username agar RLS dapat memetakan akun ke baris =====
DO $$
DECLARE a TEXT[];
BEGIN
  FOREACH a SLICE 1 IN ARRAY ARRAY[
    ['andi_ops','GANTI_PASSWORD_PETUGAS','role_tol_petugas'],
    ['bayu_ops','GANTI_PASSWORD_PETUGAS2','role_tol_petugas'],
    ['eka_staff','GANTI_PASSWORD_STAFF','role_tol_staff'],
    ['gita_spv','GANTI_PASSWORD_SUPERVISOR','role_tol_supervisor'],
    ['indra_mgr','GANTI_PASSWORD_MANAGER','role_tol_manager'],
    ['tol_laporan','GANTI_PASSWORD_LAPORAN','role_tol_laporan']]
  LOOP
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = a[1]) THEN
      BEGIN
        EXECUTE format('ALTER ROLE %I LOGIN PASSWORD %L', a[1], a[2]);
      EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'Akun % sudah ada dan dibuat role lain; password tidak diubah', a[1];
      END;
    ELSE
      EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', a[1], a[2]);
    END IF;
    EXECUTE format('GRANT %I TO %I', a[3], a[1]);
  END LOOP;
END $$;

-- Bukti konfigurasi hak akses
SELECT grantee, table_name, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS hak
  FROM information_schema.role_table_grants
 WHERE table_schema = 'tol' AND grantee LIKE 'role_tol_%'
 GROUP BY grantee, table_name ORDER BY grantee, table_name;
