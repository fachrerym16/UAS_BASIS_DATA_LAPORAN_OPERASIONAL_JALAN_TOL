-- 03_functions_triggers.sql : trigger, function (PL/pgSQL), cursor, exception handling
-- Padanan Oracle: PL/SQL trigger/procedure -> PL/pgSQL function + trigger;
-- RAISE_APPLICATION_ERROR -> RAISE EXCEPTION; EXCEPTION WHEN ... -> blok EXCEPTION PL/pgSQL.
SET search_path TO tol, public;

-- Pengguna yang sedang bertindak, dikirim aplikasi lewat set_config('tol.id_pengguna', ...)
CREATE OR REPLACE FUNCTION fn_pengubah(p_default INTEGER) RETURNS INTEGER
LANGUAGE sql STABLE AS $$
  SELECT COALESCE(NULLIF(current_setting('tol.id_pengguna', true), '')::INTEGER, p_default)
$$;

-- ===== LAPORAN_KEJADIAN =====
CREATE OR REPLACE FUNCTION trg_laporan_bi() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_ok BOOLEAN;
BEGIN
  SELECT p.status_aktif AND r.nama_role IN ('petugas_operasional','staff_officer') INTO v_ok
    FROM pengguna p JOIN role r USING (id_role) WHERE p.id_pengguna = NEW.id_pengguna_pelapor;
  IF v_ok IS FALSE THEN   -- NULL (pelapor tidak ada) dibiarkan agar ditolak FK
    RAISE EXCEPTION 'Pelapor tidak aktif atau tidak berhak membuat laporan';
  END IF;
  IF NEW.status_laporan <> 'baru' OR NEW.waktu_tiba_tkp IS NOT NULL OR NEW.waktu_selesai IS NOT NULL THEN
    RAISE EXCEPTION 'Laporan baru harus berstatus baru tanpa waktu tiba/selesai';
  END IF;
  IF NEW.waktu_lapor > LOCALTIMESTAMP + INTERVAL '5 minutes' THEN
    RAISE EXCEPTION 'Waktu lapor tidak boleh di masa depan';
  END IF;
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION trg_laporan_bu() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_n INTEGER;
BEGIN
  -- Detail kejadian terkunci setelah laporan diajukan untuk approval
  IF OLD.status_laporan IN ('menunggu_approval','disetujui_supervisor','selesai','ditolak') AND
     (NEW.id_pengguna_pelapor, NEW.id_kategori, NEW.waktu_lapor, NEW.lokasi_km, NEW.lokasi_jalur,
      NEW.waktu_tiba_tkp, NEW.waktu_selesai)
     IS DISTINCT FROM
     (OLD.id_pengguna_pelapor, OLD.id_kategori, OLD.waktu_lapor, OLD.lokasi_km, OLD.lokasi_jalur,
      OLD.waktu_tiba_tkp, OLD.waktu_selesai) THEN
    RAISE EXCEPTION 'Detail laporan terkunci setelah diajukan untuk approval';
  END IF;

  IF NEW.status_laporan IS DISTINCT FROM OLD.status_laporan THEN
    CASE
      WHEN OLD.status_laporan = 'baru' AND NEW.status_laporan = 'menuju_tkp' THEN
        SELECT COUNT(*) INTO v_n FROM penanganan_laporan
         WHERE id_laporan = NEW.id_laporan AND peran_unit = 'utama';
        IF v_n = 0 THEN
          RAISE EXCEPTION 'Belum ada unit utama yang ditugaskan';
        END IF;
      WHEN OLD.status_laporan = 'menuju_tkp' AND NEW.status_laporan = 'ditangani' THEN
        NEW.waktu_tiba_tkp := COALESCE(NEW.waktu_tiba_tkp, LOCALTIMESTAMP(0));
      WHEN OLD.status_laporan = 'ditangani' AND NEW.status_laporan = 'menunggu_approval' THEN
        NEW.waktu_selesai := COALESCE(NEW.waktu_selesai, LOCALTIMESTAMP(0));
      WHEN (OLD.status_laporan = 'menunggu_approval' AND NEW.status_laporan IN ('disetujui_supervisor','ditolak'))
        OR (OLD.status_laporan = 'disetujui_supervisor' AND NEW.status_laporan IN ('selesai','ditolak')) THEN
        -- hanya boleh terjadi lewat baris APPROVAL (trigger trg_approval_ai)
        SELECT COUNT(*) INTO v_n FROM approval
         WHERE id_laporan = NEW.id_laporan
           AND tahap = CASE OLD.status_laporan WHEN 'menunggu_approval' THEN 1 ELSE 2 END
           AND keputusan = CASE NEW.status_laporan WHEN 'ditolak' THEN 'ditolak' ELSE 'disetujui' END;
        IF v_n = 0 THEN
          RAISE EXCEPTION 'Perubahan status approval harus melalui tabel approval';
        END IF;
      ELSE
        RAISE EXCEPTION 'Transisi status laporan tidak sah: % -> %', OLD.status_laporan, NEW.status_laporan;
    END CASE;
  END IF;
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION trg_laporan_aiu() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  -- Setiap perubahan status otomatis dicatat (BR-04)
  INSERT INTO riwayat_status (id_laporan, status_lama, status_baru, waktu_perubahan, id_pengguna_pengubah, catatan)
  VALUES (NEW.id_laporan,
          CASE WHEN TG_OP = 'UPDATE' THEN OLD.status_laporan END,
          NEW.status_laporan, LOCALTIMESTAMP(0),
          fn_pengubah(NEW.id_pengguna_pelapor),
          NULLIF(current_setting('tol.catatan', true), ''));
  -- Unit dilepas kembali ke siaga setelah penanganan selesai
  IF NEW.status_laporan = 'menunggu_approval' THEN
    UPDATE unit_petugas SET status_unit = 'siaga'
     WHERE status_unit = 'bertugas'
       AND id_unit IN (SELECT id_unit FROM penanganan_laporan WHERE id_laporan = NEW.id_laporan);
  END IF;
  RETURN NULL;
END $$;

CREATE OR REPLACE FUNCTION trg_laporan_bd() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.status_laporan <> 'baru' THEN
    RAISE EXCEPTION 'Hanya laporan berstatus baru (salah input) yang dapat dihapus';
  END IF;
  RETURN OLD;
END $$;

CREATE TRIGGER trg_laporan_bi BEFORE INSERT ON laporan_kejadian
  FOR EACH ROW EXECUTE FUNCTION trg_laporan_bi();
CREATE TRIGGER trg_laporan_bu BEFORE UPDATE ON laporan_kejadian
  FOR EACH ROW EXECUTE FUNCTION trg_laporan_bu();
CREATE TRIGGER trg_laporan_ai AFTER INSERT ON laporan_kejadian
  FOR EACH ROW EXECUTE FUNCTION trg_laporan_aiu();
CREATE TRIGGER trg_laporan_au AFTER UPDATE OF status_laporan ON laporan_kejadian
  FOR EACH ROW WHEN (OLD.status_laporan IS DISTINCT FROM NEW.status_laporan)
  EXECUTE FUNCTION trg_laporan_aiu();
CREATE TRIGGER trg_laporan_bd BEFORE DELETE ON laporan_kejadian
  FOR EACH ROW EXECUTE FUNCTION trg_laporan_bd();

-- ===== PENANGANAN_LAPORAN =====
CREATE OR REPLACE FUNCTION trg_penanganan_bi() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_status_lap VARCHAR(25); v_kat VARCHAR(20); v_jenis VARCHAR(10); v_status_unit VARCHAR(10);
BEGIN
  -- pasangan yang sudah ada dibiarkan agar ditolak PRIMARY KEY (pesan duplikat lebih jelas)
  IF EXISTS (SELECT 1 FROM penanganan_laporan WHERE id_laporan = NEW.id_laporan AND id_unit = NEW.id_unit) THEN
    RETURN NEW;
  END IF;
  SELECT l.status_laporan, k.nama_kategori INTO v_status_lap, v_kat
    FROM laporan_kejadian l JOIN kategori_kejadian k USING (id_kategori)
   WHERE l.id_laporan = NEW.id_laporan;
  -- kunci baris unit agar dua penugasan bersamaan diproses berurutan
  SELECT jenis_unit, status_unit INTO v_jenis, v_status_unit
    FROM unit_petugas WHERE id_unit = NEW.id_unit FOR UPDATE;
  IF v_status_lap NOT IN ('baru','menuju_tkp','ditangani') THEN
    RAISE EXCEPTION 'Unit hanya dapat ditugaskan pada laporan yang masih berjalan';
  END IF;
  IF v_status_unit <> 'siaga' THEN
    RAISE EXCEPTION 'Unit sedang bertugas atau nonaktif';
  END IF;
  IF NEW.peran_unit = 'utama' AND NOT (
       (v_kat = 'kecelakaan'      AND v_jenis IN ('patroli','rescue')) OR
       (v_kat = 'kendaraan_mogok' AND v_jenis IN ('derek','patroli')) OR
       (v_kat = 'gangguan_lain'   AND v_jenis IN ('patroli','derek','rescue'))) THEN
    RAISE EXCEPTION 'Jenis unit % tidak sesuai untuk kategori %', v_jenis, v_kat;
  END IF;
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION trg_penanganan_ai() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  UPDATE unit_petugas SET status_unit = 'bertugas' WHERE id_unit = NEW.id_unit;
  RETURN NULL;
END $$;

CREATE TRIGGER trg_penanganan_bi BEFORE INSERT ON penanganan_laporan
  FOR EACH ROW EXECUTE FUNCTION trg_penanganan_bi();
CREATE TRIGGER trg_penanganan_ai AFTER INSERT ON penanganan_laporan
  FOR EACH ROW EXECUTE FUNCTION trg_penanganan_ai();

-- ===== APPROVAL berjenjang (BR-05) =====
CREATE OR REPLACE FUNCTION trg_approval_bi() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_status VARCHAR(25); v_role VARCHAR(30);
BEGIN
  SELECT status_laporan INTO v_status FROM laporan_kejadian
   WHERE id_laporan = NEW.id_laporan FOR UPDATE;
  SELECT r.nama_role INTO v_role FROM pengguna p JOIN role r USING (id_role)
   WHERE p.id_pengguna = NEW.id_pengguna_penyetuju AND p.status_aktif;
  IF (NEW.tahap = 1 AND v_role IS DISTINCT FROM 'supervisor') OR
     (NEW.tahap = 2 AND v_role IS DISTINCT FROM 'manager') THEN
    RAISE EXCEPTION 'Penyetuju tidak memiliki role untuk approval tahap %', NEW.tahap;
  END IF;
  IF (NEW.tahap = 1 AND v_status IS DISTINCT FROM 'menunggu_approval') OR
     (NEW.tahap = 2 AND v_status IS DISTINCT FROM 'disetujui_supervisor') THEN
    RAISE EXCEPTION 'Urutan approval tidak sah (status laporan: %)', COALESCE(v_status, 'tidak ada');
  END IF;
  NEW.waktu_keputusan := LOCALTIMESTAMP(0);
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION trg_approval_ai() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('tol.id_pengguna', NEW.id_pengguna_penyetuju::TEXT, true);
  PERFORM set_config('tol.catatan', COALESCE(NEW.catatan, 'Approval tahap ' || NEW.tahap), true);
  UPDATE laporan_kejadian
     SET status_laporan = CASE WHEN NEW.keputusan = 'ditolak' THEN 'ditolak'
                               WHEN NEW.tahap = 1 THEN 'disetujui_supervisor' ELSE 'selesai' END
   WHERE id_laporan = NEW.id_laporan;
  PERFORM set_config('tol.catatan', '', true);
  RETURN NULL;
END $$;

CREATE TRIGGER trg_approval_bi BEFORE INSERT ON approval
  FOR EACH ROW EXECUTE FUNCTION trg_approval_bi();
CREATE TRIGGER trg_approval_ai AFTER INSERT ON approval
  FOR EACH ROW EXECUTE FUNCTION trg_approval_ai();

-- ===== Jejak audit append-only =====
CREATE OR REPLACE FUNCTION trg_append_only() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  -- izinkan hanya penghapusan berantai ketika laporan induk (status baru) dihapus
  IF TG_OP = 'DELETE' AND NOT EXISTS
     (SELECT 1 FROM laporan_kejadian WHERE id_laporan = OLD.id_laporan) THEN
    RETURN OLD;
  END IF;
  RAISE EXCEPTION 'Tabel % bersifat append-only', TG_TABLE_NAME;
END $$;

CREATE TRIGGER trg_riwayat_append_only BEFORE UPDATE OR DELETE ON riwayat_status
  FOR EACH ROW EXECUTE FUNCTION trg_append_only();
CREATE TRIGGER trg_approval_append_only BEFORE UPDATE OR DELETE ON approval
  FOR EACH ROW EXECUTE FUNCTION trg_append_only();

-- ===== Function dengan exception handling =====
-- Membuat laporan; error teknis diterjemahkan menjadi pesan yang dipahami pengguna
CREATE OR REPLACE FUNCTION fn_buat_laporan(p_pelapor INTEGER, p_kategori SMALLINT, p_waktu TIMESTAMP,
  p_km VARCHAR, p_jalur CHAR, p_uraian TEXT) RETURNS INTEGER LANGUAGE plpgsql AS $$
DECLARE v_id INTEGER;
BEGIN
  PERFORM set_config('tol.id_pengguna', p_pelapor::TEXT, true);
  INSERT INTO laporan_kejadian (id_pengguna_pelapor, id_kategori, waktu_lapor, lokasi_km, lokasi_jalur, uraian_kejadian)
  VALUES (p_pelapor, p_kategori, p_waktu, p_km, p_jalur, p_uraian)
  RETURNING id_laporan INTO v_id;
  RETURN v_id;
EXCEPTION
  WHEN foreign_key_violation THEN
    RAISE EXCEPTION 'Pelapor atau kategori tidak terdaftar' USING ERRCODE = '23503', DETAIL = SQLERRM;
  WHEN check_violation THEN
    RAISE EXCEPTION 'Format lokasi KM atau jalur tidak valid' USING ERRCODE = '23514', DETAIL = SQLERRM;
END $$;

-- Menugaskan unit; duplikat ditangani tanpa menghentikan proses (padanan CONTINUE HANDLER)
CREATE OR REPLACE FUNCTION fn_tugaskan_unit(p_laporan INTEGER, p_kode_unit VARCHAR, p_peran VARCHAR,
  p_petugas VARCHAR) RETURNS TEXT LANGUAGE plpgsql AS $$
DECLARE v_unit SMALLINT;
BEGIN
  SELECT id_unit INTO STRICT v_unit FROM unit_petugas WHERE kode_unit = p_kode_unit;
  INSERT INTO penanganan_laporan (id_laporan, id_unit, peran_unit, nama_petugas_pelaksana)
  VALUES (p_laporan, v_unit, p_peran, p_petugas);
  RETURN 'BERHASIL: unit ' || p_kode_unit || ' ditugaskan';
EXCEPTION
  WHEN no_data_found THEN
    RAISE EXCEPTION 'Unit % tidak terdaftar', p_kode_unit USING ERRCODE = 'P0002';
  WHEN unique_violation THEN
    RETURN 'GAGAL: unit ' || p_kode_unit || ' sudah tercatat pada laporan ' || p_laporan;
END $$;

-- Mengubah status lapangan dengan mencatat siapa yang mengubah
CREATE OR REPLACE FUNCTION fn_ubah_status(p_laporan INTEGER, p_status VARCHAR, p_pengguna INTEGER,
  p_catatan VARCHAR DEFAULT NULL) RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('tol.id_pengguna', p_pengguna::TEXT, true);
  PERFORM set_config('tol.catatan', COALESCE(p_catatan, ''), true);
  UPDATE laporan_kejadian SET status_laporan = p_status WHERE id_laporan = p_laporan;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Laporan % tidak ditemukan', p_laporan USING ERRCODE = 'P0002';
  END IF;
  PERFORM set_config('tol.catatan', '', true);
END $$;

-- ===== Cursor eksplisit: rekap respon time per unit (pengganti hitung manual REKAP RESPON TIME) =====
-- ASUMSI: batas respon time 30 menit (perlu dikonfirmasi dengan ketentuan SPM yang berlaku)
CREATE OR REPLACE FUNCTION fn_rekap_respon_unit(p_awal DATE, p_akhir DATE, p_batas_menit NUMERIC DEFAULT 30)
RETURNS TABLE (kode_unit VARCHAR, jenis_unit VARCHAR, jumlah_penanganan INTEGER,
               rata_respon_menit NUMERIC, maks_respon_menit NUMERIC, melewati_batas INTEGER)
LANGUAGE plpgsql AS $$
DECLARE
  cur_unit CURSOR FOR SELECT u.id_unit, u.kode_unit, u.jenis_unit FROM unit_petugas u ORDER BY u.kode_unit;
  r RECORD;
BEGIN
  IF p_akhir < p_awal THEN
    RAISE EXCEPTION 'Periode tidak valid: % sampai %', p_awal, p_akhir USING ERRCODE = '22023';
  END IF;
  OPEN cur_unit;
  LOOP
    FETCH cur_unit INTO r;
    EXIT WHEN NOT FOUND;
    SELECT COUNT(*), ROUND(AVG(l.respon_time_menit), 2), MAX(l.respon_time_menit),
           COUNT(*) FILTER (WHERE l.respon_time_menit > p_batas_menit)
      INTO jumlah_penanganan, rata_respon_menit, maks_respon_menit, melewati_batas
      FROM penanganan_laporan pl JOIN laporan_kejadian l USING (id_laporan)
     WHERE pl.id_unit = r.id_unit AND pl.peran_unit = 'utama'
       AND l.respon_time_menit IS NOT NULL
       AND l.waktu_lapor >= p_awal AND l.waktu_lapor < p_akhir + 1;
    kode_unit := r.kode_unit; jenis_unit := r.jenis_unit;
    IF jumlah_penanganan > 0 THEN
      RETURN NEXT;
    END IF;
  END LOOP;
  CLOSE cur_unit;
END $$;

-- ===== Cursor berparameter: laporan yang tertahan di approval melewati ambang =====
CREATE OR REPLACE FUNCTION fn_laporan_tertunda(p_per TIMESTAMP, p_batas_jam INTEGER DEFAULT 24)
RETURNS TABLE (id_laporan INTEGER, status_laporan VARCHAR, menunggu_sejak TIMESTAMP, lama_jam NUMERIC)
LANGUAGE plpgsql AS $$
DECLARE
  cur_tunda CURSOR (c_per TIMESTAMP) FOR
    SELECT l.id_laporan, l.status_laporan, MAX(rs.waktu_perubahan) AS sejak
      FROM laporan_kejadian l JOIN riwayat_status rs
        ON rs.id_laporan = l.id_laporan AND rs.status_baru = l.status_laporan
     WHERE l.status_laporan IN ('menunggu_approval','disetujui_supervisor')
     GROUP BY l.id_laporan, l.status_laporan ORDER BY l.id_laporan;
BEGIN
  FOR r IN cur_tunda(p_per) LOOP
    IF p_per - r.sejak > make_interval(hours => p_batas_jam) THEN
      id_laporan := r.id_laporan; status_laporan := r.status_laporan; menunggu_sejak := r.sejak;
      lama_jam := ROUND(EXTRACT(EPOCH FROM (p_per - r.sejak)) / 3600.0, 1);
      RETURN NEXT;
    END IF;
  END LOOP;
END $$;

-- Fungsi trigger dijalankan dengan hak pemilik skema (SECURITY DEFINER) agar akun berhak-terbatas
-- tidak perlu diberi hak langsung ke riwayat_status/unit_petugas; search_path dikunci demi keamanan.
ALTER FUNCTION trg_laporan_bi()    SECURITY DEFINER SET search_path = tol, pg_temp;
ALTER FUNCTION trg_laporan_bu()    SECURITY DEFINER SET search_path = tol, pg_temp;
ALTER FUNCTION trg_laporan_aiu()   SECURITY DEFINER SET search_path = tol, pg_temp;
ALTER FUNCTION trg_laporan_bd()    SECURITY DEFINER SET search_path = tol, pg_temp;
ALTER FUNCTION trg_penanganan_bi() SECURITY DEFINER SET search_path = tol, pg_temp;
ALTER FUNCTION trg_penanganan_ai() SECURITY DEFINER SET search_path = tol, pg_temp;
ALTER FUNCTION trg_approval_bi()   SECURITY DEFINER SET search_path = tol, pg_temp;
ALTER FUNCTION trg_approval_ai()   SECURITY DEFINER SET search_path = tol, pg_temp;
ALTER FUNCTION trg_append_only()   SECURITY DEFINER SET search_path = tol, pg_temp;
-- Function biasa juga dikunci search_path-nya agar tetap benar ketika dipanggil dari sesi
-- yang search_path-nya hanya "public" (misalnya SQL Editor Supabase).
ALTER FUNCTION fn_pengubah(INTEGER) SET search_path = tol, pg_temp;
ALTER FUNCTION fn_buat_laporan(INTEGER,SMALLINT,TIMESTAMP,VARCHAR,CHAR,TEXT) SET search_path = tol, pg_temp;
ALTER FUNCTION fn_tugaskan_unit(INTEGER,VARCHAR,VARCHAR,VARCHAR) SET search_path = tol, pg_temp;
ALTER FUNCTION fn_ubah_status(INTEGER,VARCHAR,INTEGER,VARCHAR) SET search_path = tol, pg_temp;
ALTER FUNCTION fn_rekap_respon_unit(DATE,DATE,NUMERIC) SET search_path = tol, pg_temp;
ALTER FUNCTION fn_laporan_tertunda(TIMESTAMP,INTEGER) SET search_path = tol, pg_temp;
