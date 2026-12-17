-- 01_ddl.sql : skema Sistem Laporan Operasional Jalan Tol (PostgreSQL 15+/Supabase)
-- Semua objek berada di schema "tol" agar mudah dipasang ulang tanpa menyentuh schema lain.
-- Pemasangan ulang yang aman: jalankan install.sql (DROP SCHEMA tol CASCADE lalu buat ulang).

CREATE SCHEMA tol;
SET search_path TO tol, public;

-- ===== Data master =====
CREATE TABLE role (
  id_role             SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nama_role           VARCHAR(30)  NOT NULL,
  deskripsi_hak_akses VARCHAR(255) NOT NULL,
  CONSTRAINT uq_role_nama UNIQUE (nama_role),
  CONSTRAINT ck_role_nama CHECK (nama_role IN ('petugas_operasional','staff_officer','supervisor','manager'))
);

CREATE TABLE pengguna (
  id_pengguna   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_role       SMALLINT     NOT NULL,
  nama_lengkap  VARCHAR(100) NOT NULL,
  username      VARCHAR(50)  NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  no_hp         VARCHAR(15),
  unit_kerja    VARCHAR(50),
  status_aktif  BOOLEAN      NOT NULL DEFAULT TRUE,
  created_at    TIMESTAMP    NOT NULL DEFAULT LOCALTIMESTAMP(0),
  CONSTRAINT uq_pengguna_username UNIQUE (username),
  CONSTRAINT ck_pengguna_username CHECK (username ~ '^[a-z0-9_]{3,50}$'),
  CONSTRAINT ck_pengguna_hp CHECK (no_hp IS NULL OR no_hp ~ '^08[0-9]{8,13}$'),
  CONSTRAINT fk_pengguna_role FOREIGN KEY (id_role) REFERENCES role(id_role)
    ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE kategori_kejadian (
  id_kategori   SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nama_kategori VARCHAR(20) NOT NULL,
  sub_kendala   VARCHAR(50) NOT NULL,
  CONSTRAINT uq_kategori UNIQUE (nama_kategori, sub_kendala),
  CONSTRAINT ck_kategori_nama CHECK (nama_kategori IN ('kecelakaan','kendaraan_mogok','gangguan_lain'))
);

CREATE TABLE unit_petugas (
  id_unit         SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  kode_unit       VARCHAR(10)  NOT NULL,
  jenis_unit      VARCHAR(10)  NOT NULL,
  posisi_siaga_km VARCHAR(7)   NOT NULL,
  status_unit     VARCHAR(10)  NOT NULL DEFAULT 'siaga',
  CONSTRAINT uq_unit_kode UNIQUE (kode_unit),
  CONSTRAINT ck_unit_jenis CHECK (jenis_unit IN ('patroli','derek','rescue','ambulans')),
  CONSTRAINT ck_unit_km CHECK (posisi_siaga_km ~ '^[0-9]{1,3}\+[0-9]{3}$'),
  CONSTRAINT ck_unit_status CHECK (status_unit IN ('siaga','bertugas','nonaktif'))
);

-- ===== Transaksi pusat =====
CREATE TABLE laporan_kejadian (
  id_laporan          INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_pengguna_pelapor INTEGER     NOT NULL,
  id_kategori         SMALLINT    NOT NULL,
  waktu_lapor         TIMESTAMP(0) NOT NULL,
  lokasi_km           VARCHAR(7)  NOT NULL,
  lokasi_jalur        CHAR(1)     NOT NULL,
  uraian_kejadian     TEXT        NOT NULL,
  status_laporan      VARCHAR(25) NOT NULL DEFAULT 'baru',
  waktu_tiba_tkp      TIMESTAMP(0),
  waktu_selesai       TIMESTAMP(0),
  -- Kolom turunan dihitung DBMS (padanan virtual column Oracle); tidak dapat diinput manual
  respon_time_menit   NUMERIC(8,2) GENERATED ALWAYS AS
                      (ROUND(EXTRACT(EPOCH FROM (waktu_tiba_tkp - waktu_lapor)) / 60.0, 2)) STORED,
  durasi_penanganan_menit NUMERIC(8,2) GENERATED ALWAYS AS
                      (ROUND(EXTRACT(EPOCH FROM (waktu_selesai - waktu_tiba_tkp)) / 60.0, 2)) STORED,
  created_at          TIMESTAMP(0) NOT NULL DEFAULT LOCALTIMESTAMP(0),
  CONSTRAINT ck_laporan_km CHECK (lokasi_km ~ '^[0-9]{1,3}\+[0-9]{3}$'),
  CONSTRAINT ck_laporan_jalur CHECK (lokasi_jalur IN ('A','B')),
  CONSTRAINT ck_laporan_status CHECK (status_laporan IN
    ('baru','menuju_tkp','ditangani','menunggu_approval','disetujui_supervisor','selesai','ditolak')),
  CONSTRAINT ck_laporan_tiba CHECK (waktu_tiba_tkp IS NULL OR waktu_tiba_tkp >= waktu_lapor),
  CONSTRAINT ck_laporan_selesai CHECK (waktu_selesai IS NULL OR
    (waktu_tiba_tkp IS NOT NULL AND waktu_selesai >= waktu_tiba_tkp)),
  CONSTRAINT fk_laporan_pelapor FOREIGN KEY (id_pengguna_pelapor) REFERENCES pengguna(id_pengguna)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_laporan_kategori FOREIGN KEY (id_kategori) REFERENCES kategori_kejadian(id_kategori)
    ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE kendaraan_terlibat (
  id_kendaraan_terlibat INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_laporan       INTEGER     NOT NULL,
  jenis_kendaraan  VARCHAR(30) NOT NULL,
  nomor_polisi     VARCHAR(12),
  golongan         VARCHAR(3)  NOT NULL,
  nama_pelapor     VARCHAR(100),
  no_hp_pelapor    VARCHAR(15),
  CONSTRAINT ck_kendaraan_golongan CHECK (golongan IN ('I','II','III','IV','V')),
  CONSTRAINT ck_kendaraan_hp CHECK (no_hp_pelapor IS NULL OR no_hp_pelapor ~ '^08[0-9]{8,13}$'),
  CONSTRAINT fk_kendaraan_laporan FOREIGN KEY (id_laporan) REFERENCES laporan_kejadian(id_laporan)
    ON DELETE CASCADE ON UPDATE RESTRICT
);

CREATE TABLE foto_dokumentasi (
  id_foto                INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_laporan             INTEGER      NOT NULL,
  id_pengguna_pengunggah INTEGER      NOT NULL,
  url_file               VARCHAR(255) NOT NULL,
  timestamp_foto         TIMESTAMP(0) NOT NULL,
  tahap_dokumentasi      VARCHAR(10)  NOT NULL,
  CONSTRAINT uq_foto_url UNIQUE (url_file),
  CONSTRAINT ck_foto_tahap CHECK (tahap_dokumentasi IN ('tiba_tkp','proses','selesai')),
  CONSTRAINT fk_foto_laporan FOREIGN KEY (id_laporan) REFERENCES laporan_kejadian(id_laporan)
    ON DELETE CASCADE ON UPDATE RESTRICT,
  CONSTRAINT fk_foto_pengunggah FOREIGN KEY (id_pengguna_pengunggah) REFERENCES pengguna(id_pengguna)
    ON DELETE RESTRICT ON UPDATE RESTRICT
);

-- Entitas asosiatif: memecah relasi M:N laporan-unit (pola teks "211, G02" pada Excel)
CREATE TABLE penanganan_laporan (
  id_laporan             INTEGER     NOT NULL,
  id_unit                SMALLINT    NOT NULL,
  peran_unit             VARCHAR(10) NOT NULL DEFAULT 'utama',
  nama_petugas_pelaksana VARCHAR(100) NOT NULL,
  waktu_ditugaskan       TIMESTAMP(0) NOT NULL DEFAULT LOCALTIMESTAMP(0),
  CONSTRAINT pk_penanganan PRIMARY KEY (id_laporan, id_unit),
  CONSTRAINT ck_penanganan_peran CHECK (peran_unit IN ('utama','pendukung')),
  CONSTRAINT fk_penanganan_laporan FOREIGN KEY (id_laporan) REFERENCES laporan_kejadian(id_laporan)
    ON DELETE CASCADE ON UPDATE RESTRICT,
  CONSTRAINT fk_penanganan_unit FOREIGN KEY (id_unit) REFERENCES unit_petugas(id_unit)
    ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE riwayat_status (
  id_riwayat           INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_laporan           INTEGER      NOT NULL,
  status_lama          VARCHAR(25),
  status_baru          VARCHAR(25)  NOT NULL,
  waktu_perubahan      TIMESTAMP(0) NOT NULL DEFAULT LOCALTIMESTAMP(0),
  id_pengguna_pengubah INTEGER      NOT NULL,
  catatan              VARCHAR(255),
  CONSTRAINT fk_riwayat_laporan FOREIGN KEY (id_laporan) REFERENCES laporan_kejadian(id_laporan)
    ON DELETE CASCADE ON UPDATE RESTRICT,
  CONSTRAINT fk_riwayat_pengubah FOREIGN KEY (id_pengguna_pengubah) REFERENCES pengguna(id_pengguna)
    ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE approval (
  id_approval           INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_laporan            INTEGER      NOT NULL,
  id_pengguna_penyetuju INTEGER      NOT NULL,
  tahap                 SMALLINT     NOT NULL,
  keputusan             VARCHAR(10)  NOT NULL,
  catatan               VARCHAR(255),
  waktu_keputusan       TIMESTAMP(0) NOT NULL DEFAULT LOCALTIMESTAMP(0),
  CONSTRAINT uq_approval_tahap UNIQUE (id_laporan, tahap),
  CONSTRAINT ck_approval_tahap CHECK (tahap IN (1,2)),
  CONSTRAINT ck_approval_keputusan CHECK (keputusan IN ('disetujui','ditolak')),
  CONSTRAINT ck_approval_catatan CHECK (keputusan = 'disetujui' OR catatan IS NOT NULL),
  CONSTRAINT fk_approval_laporan FOREIGN KEY (id_laporan) REFERENCES laporan_kejadian(id_laporan)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_approval_penyetuju FOREIGN KEY (id_pengguna_penyetuju) REFERENCES pengguna(id_pengguna)
    ON DELETE RESTRICT ON UPDATE RESTRICT
);

-- Indeks pada kolom FK (PostgreSQL tidak membuatnya otomatis)
CREATE INDEX ix_pengguna_role       ON pengguna (id_role);
CREATE INDEX ix_laporan_pelapor     ON laporan_kejadian (id_pengguna_pelapor);
CREATE INDEX ix_laporan_kategori    ON laporan_kejadian (id_kategori);
CREATE INDEX ix_kendaraan_laporan   ON kendaraan_terlibat (id_laporan);
CREATE INDEX ix_foto_laporan        ON foto_dokumentasi (id_laporan);
CREATE INDEX ix_riwayat_laporan     ON riwayat_status (id_laporan);
CREATE INDEX ix_approval_penyetuju  ON approval (id_pengguna_penyetuju);

-- Contoh ALTER TABLE (diminta soal): menambah komentar dan constraint setelah tabel dibuat
ALTER TABLE unit_petugas ADD CONSTRAINT ck_unit_kode CHECK (kode_unit ~ '^[A-Z0-9]{2,10}$');
COMMENT ON TABLE laporan_kejadian IS 'Entitas pusat: satu baris = satu kejadian di ruas tol';
COMMENT ON COLUMN pengguna.password_hash IS 'Hash kata sandi, tidak pernah teks asli';
