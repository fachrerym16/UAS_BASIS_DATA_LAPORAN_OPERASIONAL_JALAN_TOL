-- install.sql : pemasangan lengkap dari skema kosong (gabungan 01, 02, 03, 04, 07, 09).
-- Bisa ditempel utuh ke Supabase SQL Editor atau dijalankan: psql -f install.sql
-- PERINGATAN: menghapus schema tol beserta seluruh isinya lalu membuat ulang.
DROP SCHEMA IF EXISTS tol CASCADE;

-- ================= 01_ddl.sql =================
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

-- ================= 02_seed.sql =================
-- 02_seed.sql : data uji SINTETIS (bukan data operasional nyata).
-- Dijalankan SEBELUM trigger dipasang karena berisi data historis yang statusnya sudah lanjut.
SET search_path TO tol, public;
BEGIN;
INSERT INTO role (id_role, nama_role, deskripsi_hak_akses) OVERRIDING SYSTEM VALUE VALUES
(1,'petugas_operasional','Input laporan, update status lapangan, unggah foto'),
(2,'staff_officer','Monitor, review, edit, hapus laporan salah input, ekspor rekap'),
(3,'supervisor','Approval tahap 1'),
(4,'manager','Approval tahap akhir dan rekap periodik');
INSERT INTO pengguna (id_pengguna,id_role,nama_lengkap,username,password_hash,no_hp,unit_kerja,status_aktif,created_at) OVERRIDING SYSTEM VALUE VALUES
(1,1,'Andi Saputra','andi_ops',md5('uji-lab-andi_ops'),'081200000001','Patroli 211',TRUE,'2026-08-01 08:00:00'),
(2,1,'Bayu Pratama','bayu_ops',md5('uji-lab-bayu_ops'),'081200000002','Patroli 212',TRUE,'2026-08-01 08:00:00'),
(3,1,'Citra Lestari','citra_ops',md5('uji-lab-citra_ops'),'081200000003','Derek',TRUE,'2026-08-01 08:00:00'),
(4,1,'Deni Kurniawan','deni_ops',md5('uji-lab-deni_ops'),'081200000004','Rescue',TRUE,'2026-08-01 08:00:00'),
(5,2,'Eka Wulandari','eka_staff',md5('uji-lab-eka_staff'),'081200000005','Traffic Management',TRUE,'2026-08-01 08:00:00'),
(6,2,'Fikri Hidayat','fikri_staff',md5('uji-lab-fikri_staff'),'081200000006','Traffic Management',TRUE,'2026-08-01 08:00:00'),
(7,3,'Gita Permata','gita_spv',md5('uji-lab-gita_spv'),'081200000007','Traffic Management',TRUE,'2026-08-01 08:00:00'),
(8,3,'Hadi Santoso','hadi_spv',md5('uji-lab-hadi_spv'),'081200000008','Traffic Management',TRUE,'2026-08-01 08:00:00'),
(9,4,'Indra Wijaya','indra_mgr',md5('uji-lab-indra_mgr'),'081200000009','Operasi',TRUE,'2026-08-01 08:00:00'),
(10,1,'Joko Susilo','joko_ops',md5('uji-lab-joko_ops'),'081200000010','Patroli 211',FALSE,'2026-08-01 08:00:00');
INSERT INTO kategori_kejadian (id_kategori,nama_kategori,sub_kendala) OVERRIDING SYSTEM VALUE VALUES
(1,'kecelakaan','tabrakan tunggal'),
(2,'kecelakaan','tabrakan beruntun'),
(3,'kendaraan_mogok','ban pecah'),
(4,'kendaraan_mogok','mesin mati'),
(5,'kendaraan_mogok','kehabisan BBM'),
(6,'kendaraan_mogok','overheat'),
(7,'gangguan_lain','benda di jalan'),
(8,'gangguan_lain','genangan air'),
(9,'gangguan_lain','hewan melintas');
INSERT INTO unit_petugas (id_unit,kode_unit,jenis_unit,posisi_siaga_km,status_unit) OVERRIDING SYSTEM VALUE VALUES
(1,'211','patroli','12+000','bertugas'),
(2,'212','patroli','26+000','siaga'),
(3,'G01','derek','8+000','bertugas'),
(4,'G02','derek','20+000','bertugas'),
(5,'G03','derek','33+000','siaga'),
(6,'R01','rescue','16+000','siaga'),
(7,'A01','ambulans','18+000','siaga'),
(8,'G04','derek','30+000','nonaktif');
INSERT INTO laporan_kejadian (id_laporan,id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian,status_laporan,waktu_tiba_tkp,waktu_selesai,created_at) OVERRIDING SYSTEM VALUE VALUES
(1,3,6,'2026-09-01 10:38:00','38+800','A','Overheat di KM 38+800 jalur A','selesai','2026-09-01 10:50:00','2026-09-01 11:18:00','2026-09-01 10:38:00'),
(2,3,6,'2026-09-04 14:58:00','16+500','B','Overheat di KM 16+500 jalur B','selesai','2026-09-04 15:23:00','2026-09-04 16:46:00','2026-09-04 14:58:00'),
(3,1,7,'2026-09-07 12:58:00','25+100','B','Benda di jalan di KM 25+100 jalur B','selesai','2026-09-07 13:35:00','2026-09-07 14:47:00','2026-09-07 12:58:00'),
(4,2,2,'2026-09-10 14:40:00','18+100','B','Tabrakan beruntun di KM 18+100 jalur B','selesai','2026-09-10 14:59:00','2026-09-10 15:17:00','2026-09-10 14:40:00'),
(5,2,7,'2026-09-13 13:44:00','38+800','B','Benda di jalan di KM 38+800 jalur B','selesai','2026-09-13 14:22:00','2026-09-13 15:23:00','2026-09-13 13:44:00'),
(6,3,3,'2026-09-16 15:59:00','28+100','A','Ban pecah di KM 28+100 jalur A','selesai','2026-09-16 16:05:00','2026-09-16 16:57:00','2026-09-16 15:59:00'),
(7,3,3,'2026-09-19 08:01:00','15+000','B','Ban pecah di KM 15+000 jalur B','selesai','2026-09-19 08:15:00','2026-09-19 09:35:00','2026-09-19 08:01:00'),
(8,3,5,'2026-09-22 16:16:00','2+300','A','Kehabisan bbm di KM 2+300 jalur A','selesai','2026-09-22 16:57:00','2026-09-22 17:23:00','2026-09-22 16:16:00'),
(9,3,4,'2026-09-25 14:14:00','14+300','A','Mesin mati di KM 14+300 jalur A','selesai','2026-09-25 14:31:00','2026-09-25 15:34:00','2026-09-25 14:14:00'),
(10,2,1,'2026-09-28 19:59:00','16+000','A','Tabrakan tunggal di KM 16+000 jalur A','selesai','2026-09-28 20:16:00','2026-09-28 20:56:00','2026-09-28 19:59:00'),
(11,3,4,'2026-10-01 10:01:00','26+700','B','Mesin mati di KM 26+700 jalur B','selesai','2026-10-01 10:33:00','2026-10-01 11:00:00','2026-10-01 10:01:00'),
(12,1,7,'2026-10-04 16:22:00','2+400','A','Benda di jalan di KM 2+400 jalur A','selesai','2026-10-04 17:05:00','2026-10-04 18:26:00','2026-10-04 16:22:00'),
(13,2,1,'2026-10-07 10:19:00','6+400','A','Tabrakan tunggal di KM 6+400 jalur A','selesai','2026-10-07 10:34:00','2026-10-07 11:30:00','2026-10-07 10:19:00'),
(14,3,5,'2026-10-10 11:14:00','12+800','B','Kehabisan bbm di KM 12+800 jalur B','selesai','2026-10-10 11:45:00','2026-10-10 11:57:00','2026-10-10 11:14:00'),
(15,2,1,'2026-10-13 19:49:00','13+400','B','Tabrakan tunggal di KM 13+400 jalur B','ditolak','2026-10-13 20:06:00','2026-10-13 21:05:00','2026-10-13 19:49:00'),
(16,3,3,'2026-10-16 08:59:00','18+000','A','Ban pecah di KM 18+000 jalur A','selesai','2026-10-16 09:20:00','2026-10-16 10:21:00','2026-10-16 08:59:00'),
(17,3,6,'2026-10-19 15:12:00','35+900','B','Overheat di KM 35+900 jalur B','selesai','2026-10-19 15:48:00','2026-10-19 17:18:00','2026-10-19 15:12:00'),
(18,4,1,'2026-10-22 08:39:00','33+400','A','Tabrakan tunggal di KM 33+400 jalur A','selesai','2026-10-22 09:04:00','2026-10-22 09:19:00','2026-10-22 08:39:00'),
(19,2,7,'2026-10-25 18:46:00','3+600','B','Benda di jalan di KM 3+600 jalur B','ditolak','2026-10-25 19:23:00','2026-10-25 19:53:00','2026-10-25 18:46:00'),
(20,2,1,'2026-10-28 08:39:00','7+600','A','Tabrakan tunggal di KM 7+600 jalur A','selesai','2026-10-28 08:47:00','2026-10-28 09:06:00','2026-10-28 08:39:00'),
(21,3,4,'2026-10-31 08:09:00','34+900','B','Mesin mati di KM 34+900 jalur B','selesai','2026-10-31 08:17:00','2026-10-31 08:43:00','2026-10-31 08:09:00'),
(22,3,4,'2026-11-03 13:29:00','39+200','B','Mesin mati di KM 39+200 jalur B','selesai','2026-11-03 13:45:00','2026-11-03 15:19:00','2026-11-03 13:29:00'),
(23,3,4,'2026-11-06 17:49:00','4+200','A','Mesin mati di KM 4+200 jalur A','selesai','2026-11-06 18:31:00','2026-11-06 19:26:00','2026-11-06 17:49:00'),
(24,4,1,'2026-11-09 06:30:00','14+400','A','Tabrakan tunggal di KM 14+400 jalur A','selesai','2026-11-09 06:39:00','2026-11-09 07:14:00','2026-11-09 06:30:00'),
(25,1,7,'2026-11-12 19:45:00','26+300','B','Benda di jalan di KM 26+300 jalur B','selesai','2026-11-12 20:28:00','2026-11-12 21:50:00','2026-11-12 19:45:00'),
(26,3,3,'2026-11-15 09:03:00','18+100','B','Ban pecah di KM 18+100 jalur B','selesai','2026-11-15 09:18:00','2026-11-15 10:04:00','2026-11-15 09:03:00'),
(27,3,5,'2026-11-18 10:03:00','39+000','B','Kehabisan bbm di KM 39+000 jalur B','selesai','2026-11-18 10:25:00','2026-11-18 10:58:00','2026-11-18 10:03:00'),
(28,3,6,'2026-11-21 12:15:00','35+600','A','Overheat di KM 35+600 jalur A','selesai','2026-11-21 12:31:00','2026-11-21 13:16:00','2026-11-21 12:15:00'),
(29,1,7,'2026-11-24 14:33:00','2+600','A','Benda di jalan di KM 2+600 jalur A','selesai','2026-11-24 14:58:00','2026-11-24 16:11:00','2026-11-24 14:33:00'),
(30,2,1,'2026-11-27 11:30:00','33+200','B','Tabrakan tunggal di KM 33+200 jalur B','selesai','2026-11-27 11:53:00','2026-11-27 12:09:00','2026-11-27 11:30:00'),
(31,2,1,'2026-11-30 12:44:00','35+900','A','Tabrakan tunggal di KM 35+900 jalur A','selesai','2026-11-30 12:59:00','2026-11-30 14:17:00','2026-11-30 12:44:00'),
(32,1,7,'2026-12-03 17:12:00','37+200','B','Benda di jalan di KM 37+200 jalur B','selesai','2026-12-03 17:20:00','2026-12-03 17:42:00','2026-12-03 17:12:00'),
(33,3,6,'2026-12-06 18:13:00','25+300','A','Overheat di KM 25+300 jalur A','selesai','2026-12-06 18:52:00','2026-12-06 19:33:00','2026-12-06 18:13:00'),
(34,2,1,'2026-12-10 14:19:00','11+200','A','Tabrakan tunggal di KM 11+200 jalur A','disetujui_supervisor','2026-12-10 14:26:00','2026-12-10 14:58:00','2026-12-10 14:19:00'),
(35,3,6,'2026-12-11 15:47:00','34+000','B','Overheat di KM 34+000 jalur B','menunggu_approval','2026-12-11 15:54:00','2026-12-11 16:40:00','2026-12-11 15:47:00'),
(36,3,6,'2026-12-12 07:22:00','8+400','B','Overheat di KM 8+400 jalur B','disetujui_supervisor','2026-12-12 07:42:00','2026-12-12 08:47:00','2026-12-12 07:22:00'),
(37,1,9,'2026-12-13 08:08:00','1+100','B','Hewan melintas di KM 1+100 jalur B','menunggu_approval','2026-12-13 08:24:00','2026-12-13 09:20:00','2026-12-13 08:08:00'),
(38,3,5,'2026-12-14 09:26:00','37+700','A','Kehabisan bbm di KM 37+700 jalur A','ditangani','2026-12-14 09:44:00',NULL,'2026-12-14 09:26:00'),
(39,1,1,'2026-12-15 10:10:00','16+200','A','Tabrakan tunggal di KM 16+200 jalur A','menuju_tkp',NULL,NULL,'2026-12-15 10:10:00'),
(40,2,7,'2026-12-16 11:57:00','30+400','B','Benda di jalan di KM 30+400 jalur B','baru',NULL,NULL,'2026-12-16 11:57:00');
INSERT INTO penanganan_laporan (id_laporan,id_unit,peran_unit,nama_petugas_pelaksana,waktu_ditugaskan) VALUES
(1,4,'utama','Rudi Hartono','2026-09-01 10:39:00'),
(2,3,'utama','Citra Lestari','2026-09-04 14:59:00'),
(3,1,'utama','Andi Saputra','2026-09-07 12:59:00'),
(4,2,'utama','Bayu Pratama','2026-09-10 14:41:00'),
(4,5,'pendukung','Sigit Prasetyo','2026-09-10 14:43:00'),
(5,2,'utama','Bayu Pratama','2026-09-13 13:45:00'),
(5,6,'pendukung','Deni Kurniawan','2026-09-13 13:47:00'),
(6,3,'utama','Citra Lestari','2026-09-16 16:00:00'),
(7,5,'utama','Sigit Prasetyo','2026-09-19 08:02:00'),
(7,2,'pendukung','Bayu Pratama','2026-09-19 08:04:00'),
(8,3,'utama','Citra Lestari','2026-09-22 16:17:00'),
(9,5,'utama','Sigit Prasetyo','2026-09-25 14:15:00'),
(10,2,'utama','Bayu Pratama','2026-09-28 20:00:00'),
(10,4,'pendukung','Rudi Hartono','2026-09-28 20:02:00'),
(11,3,'utama','Citra Lestari','2026-10-01 10:02:00'),
(12,1,'utama','Andi Saputra','2026-10-04 16:23:00'),
(13,2,'utama','Bayu Pratama','2026-10-07 10:20:00'),
(13,4,'pendukung','Rudi Hartono','2026-10-07 10:22:00'),
(14,3,'utama','Citra Lestari','2026-10-10 11:15:00'),
(15,2,'utama','Bayu Pratama','2026-10-13 19:50:00'),
(15,5,'pendukung','Sigit Prasetyo','2026-10-13 19:52:00'),
(16,4,'utama','Rudi Hartono','2026-10-16 09:00:00'),
(17,3,'utama','Citra Lestari','2026-10-19 15:13:00'),
(17,2,'pendukung','Bayu Pratama','2026-10-19 15:15:00'),
(18,6,'utama','Deni Kurniawan','2026-10-22 08:40:00'),
(18,5,'pendukung','Sigit Prasetyo','2026-10-22 08:42:00'),
(19,2,'utama','Bayu Pratama','2026-10-25 18:47:00'),
(20,2,'utama','Bayu Pratama','2026-10-28 08:40:00'),
(20,3,'pendukung','Citra Lestari','2026-10-28 08:42:00'),
(21,5,'utama','Sigit Prasetyo','2026-10-31 08:10:00'),
(21,1,'pendukung','Andi Saputra','2026-10-31 08:12:00'),
(22,5,'utama','Sigit Prasetyo','2026-11-03 13:30:00'),
(22,1,'pendukung','Andi Saputra','2026-11-03 13:32:00'),
(23,3,'utama','Citra Lestari','2026-11-06 17:50:00'),
(24,6,'utama','Deni Kurniawan','2026-11-09 06:31:00'),
(24,3,'pendukung','Citra Lestari','2026-11-09 06:33:00'),
(25,1,'utama','Andi Saputra','2026-11-12 19:46:00'),
(26,3,'utama','Citra Lestari','2026-11-15 09:04:00'),
(27,5,'utama','Sigit Prasetyo','2026-11-18 10:04:00'),
(28,4,'utama','Rudi Hartono','2026-11-21 12:16:00'),
(28,1,'pendukung','Andi Saputra','2026-11-21 12:18:00'),
(29,1,'utama','Andi Saputra','2026-11-24 14:34:00'),
(30,2,'utama','Bayu Pratama','2026-11-27 11:31:00'),
(30,5,'pendukung','Sigit Prasetyo','2026-11-27 11:33:00'),
(31,2,'utama','Bayu Pratama','2026-11-30 12:45:00'),
(31,3,'pendukung','Citra Lestari','2026-11-30 12:47:00'),
(32,1,'utama','Andi Saputra','2026-12-03 17:13:00'),
(32,6,'pendukung','Deni Kurniawan','2026-12-03 17:15:00'),
(33,4,'utama','Rudi Hartono','2026-12-06 18:14:00'),
(33,1,'pendukung','Andi Saputra','2026-12-06 18:16:00'),
(34,2,'utama','Bayu Pratama','2026-12-10 14:20:00'),
(34,4,'pendukung','Rudi Hartono','2026-12-10 14:22:00'),
(35,5,'utama','Sigit Prasetyo','2026-12-11 15:48:00'),
(35,2,'pendukung','Bayu Pratama','2026-12-11 15:50:00'),
(36,5,'utama','Sigit Prasetyo','2026-12-12 07:23:00'),
(37,1,'utama','Andi Saputra','2026-12-13 08:09:00'),
(38,4,'utama','Rudi Hartono','2026-12-14 09:27:00'),
(39,1,'utama','Andi Saputra','2026-12-15 10:11:00'),
(39,3,'pendukung','Citra Lestari','2026-12-15 10:13:00');
INSERT INTO kendaraan_terlibat (id_laporan,jenis_kendaraan,nomor_polisi,golongan,nama_pelapor,no_hp_pelapor) VALUES
(1,'Suzuki Carry Pickup','B 3350 KLP','I','Rina Susanti','081310843265'),
(2,'Suzuki Carry Pickup','B 8403 TKR','I','Ahmad Fauzi','081364318385'),
(4,'Bus pariwisata','B 2682 WRN','I','Dewi Anggraini','081338108691'),
(4,'Truk engkel','B 7089 KLP','II','Dewi Anggraini','081378879245'),
(6,'Bus pariwisata','B 2558 UXA','I','Rahmat Hidayat','081322493786'),
(7,'Mitsubishi Xpander','B 3546 WRN','I','Rahmat Hidayat','081385565813'),
(8,'Bus pariwisata','B 9398 WRN','I','Yusuf Maulana','081321767879'),
(9,'Mitsubishi Xpander','B 5396 UXA','I','Rina Susanti','081335254003'),
(10,'Mitsubishi Xpander','B 6667 SJT','I','Lina Marlina','081345581656'),
(11,'Truk trailer','B 2268 TKR','V','Fajar Ramadhan','081378784614'),
(13,'Truk gandeng','B 8456 KLP','IV','Budi Hartono','081383960418'),
(14,'Honda Brio','B 4153 UXA','I','Sinta Ayu','081341125616'),
(15,'Suzuki Carry Pickup','B 9053 WRN','I','Rina Susanti','081372352133'),
(16,'Toyota Avanza','B 8951 TKR','I','Rina Susanti','081329552455'),
(17,'Suzuki Carry Pickup','B 3522 SJT','I','Sinta Ayu','081346011984'),
(18,'Truk trailer','B 7654 UXA','V','Yusuf Maulana','081397879332'),
(20,'Bus pariwisata','B 5941 WRN','I','Sinta Ayu','081356120217'),
(21,'Toyota Avanza','B 8973 SJT','I','Budi Hartono','081351642350'),
(22,'Truk gandeng','B 6825 UXA','IV','Teguh Wibowo','081329630559'),
(23,'Truk trailer','B 6193 UXA','V','Ahmad Fauzi','081335278050'),
(24,'Truk tronton','B 4097 WRN','III','Dewi Anggraini','081360165282'),
(26,'Mitsubishi Xpander','B 1568 WRN','I','Dewi Anggraini','081340181004'),
(27,'Truk tronton','B 7452 KLP','III','Dewi Anggraini','081345434668'),
(28,'Toyota Avanza','B 8875 SJT','I','Dewi Anggraini','081347097910'),
(30,'Toyota Avanza','B 7056 WRN','I','Fajar Ramadhan','081333535527'),
(31,'Toyota Avanza','B 6257 WRN','I','Teguh Wibowo','081338166280'),
(33,'Honda Brio','B 6408 SJT','I','Budi Hartono','081373267146'),
(34,'Bus pariwisata','B 4227 UXA','I','Fajar Ramadhan','081395719229'),
(35,'Suzuki Carry Pickup','B 3491 TKR','I','Fajar Ramadhan','081310883605'),
(36,'Mitsubishi Xpander','B 3811 WRN','I','Dewi Anggraini','081340101213'),
(38,'Mitsubishi Xpander','B 8639 TKR','I','Fajar Ramadhan','081373314811'),
(39,'Toyota Avanza','B 4808 SJT','I','Fajar Ramadhan','081378270401');
INSERT INTO foto_dokumentasi (id_laporan,id_pengguna_pengunggah,url_file,timestamp_foto,tahap_dokumentasi) VALUES
(1,3,'laporan/1/tiba_1.jpg','2026-09-01 10:50:00','tiba_tkp'),
(1,3,'laporan/1/selesai_2.jpg','2026-09-01 11:18:00','selesai'),
(2,3,'laporan/2/tiba_3.jpg','2026-09-04 15:23:00','tiba_tkp'),
(2,3,'laporan/2/selesai_4.jpg','2026-09-04 16:46:00','selesai'),
(3,1,'laporan/3/tiba_5.jpg','2026-09-07 13:35:00','tiba_tkp'),
(3,1,'laporan/3/selesai_6.jpg','2026-09-07 14:47:00','selesai'),
(4,2,'laporan/4/tiba_7.jpg','2026-09-10 14:59:00','tiba_tkp'),
(4,2,'laporan/4/selesai_8.jpg','2026-09-10 15:17:00','selesai'),
(5,2,'laporan/5/tiba_9.jpg','2026-09-13 14:22:00','tiba_tkp'),
(5,2,'laporan/5/selesai_10.jpg','2026-09-13 15:23:00','selesai'),
(6,3,'laporan/6/tiba_11.jpg','2026-09-16 16:05:00','tiba_tkp'),
(6,3,'laporan/6/selesai_12.jpg','2026-09-16 16:57:00','selesai'),
(7,3,'laporan/7/tiba_13.jpg','2026-09-19 08:15:00','tiba_tkp'),
(7,3,'laporan/7/selesai_14.jpg','2026-09-19 09:35:00','selesai'),
(8,3,'laporan/8/tiba_15.jpg','2026-09-22 16:57:00','tiba_tkp'),
(8,3,'laporan/8/selesai_16.jpg','2026-09-22 17:23:00','selesai'),
(9,3,'laporan/9/tiba_17.jpg','2026-09-25 14:31:00','tiba_tkp'),
(9,3,'laporan/9/selesai_18.jpg','2026-09-25 15:34:00','selesai'),
(10,2,'laporan/10/tiba_19.jpg','2026-09-28 20:16:00','tiba_tkp'),
(10,2,'laporan/10/selesai_20.jpg','2026-09-28 20:56:00','selesai'),
(11,3,'laporan/11/tiba_21.jpg','2026-10-01 10:33:00','tiba_tkp'),
(11,3,'laporan/11/selesai_22.jpg','2026-10-01 11:00:00','selesai'),
(12,1,'laporan/12/tiba_23.jpg','2026-10-04 17:05:00','tiba_tkp'),
(12,1,'laporan/12/selesai_24.jpg','2026-10-04 18:26:00','selesai'),
(13,2,'laporan/13/tiba_25.jpg','2026-10-07 10:34:00','tiba_tkp'),
(13,2,'laporan/13/selesai_26.jpg','2026-10-07 11:30:00','selesai'),
(14,3,'laporan/14/tiba_27.jpg','2026-10-10 11:45:00','tiba_tkp'),
(14,3,'laporan/14/selesai_28.jpg','2026-10-10 11:57:00','selesai'),
(15,2,'laporan/15/tiba_29.jpg','2026-10-13 20:06:00','tiba_tkp'),
(15,2,'laporan/15/selesai_30.jpg','2026-10-13 21:05:00','selesai'),
(16,3,'laporan/16/tiba_31.jpg','2026-10-16 09:20:00','tiba_tkp'),
(16,3,'laporan/16/selesai_32.jpg','2026-10-16 10:21:00','selesai'),
(17,3,'laporan/17/tiba_33.jpg','2026-10-19 15:48:00','tiba_tkp'),
(17,3,'laporan/17/selesai_34.jpg','2026-10-19 17:18:00','selesai'),
(18,4,'laporan/18/tiba_35.jpg','2026-10-22 09:04:00','tiba_tkp'),
(18,4,'laporan/18/selesai_36.jpg','2026-10-22 09:19:00','selesai'),
(19,2,'laporan/19/tiba_37.jpg','2026-10-25 19:23:00','tiba_tkp'),
(19,2,'laporan/19/selesai_38.jpg','2026-10-25 19:53:00','selesai'),
(20,2,'laporan/20/tiba_39.jpg','2026-10-28 08:47:00','tiba_tkp'),
(20,2,'laporan/20/selesai_40.jpg','2026-10-28 09:06:00','selesai'),
(21,3,'laporan/21/tiba_41.jpg','2026-10-31 08:17:00','tiba_tkp'),
(21,3,'laporan/21/selesai_42.jpg','2026-10-31 08:43:00','selesai'),
(22,3,'laporan/22/tiba_43.jpg','2026-11-03 13:45:00','tiba_tkp'),
(22,3,'laporan/22/selesai_44.jpg','2026-11-03 15:19:00','selesai'),
(23,3,'laporan/23/tiba_45.jpg','2026-11-06 18:31:00','tiba_tkp'),
(23,3,'laporan/23/selesai_46.jpg','2026-11-06 19:26:00','selesai'),
(24,4,'laporan/24/tiba_47.jpg','2026-11-09 06:39:00','tiba_tkp'),
(24,4,'laporan/24/selesai_48.jpg','2026-11-09 07:14:00','selesai'),
(25,1,'laporan/25/tiba_49.jpg','2026-11-12 20:28:00','tiba_tkp'),
(25,1,'laporan/25/selesai_50.jpg','2026-11-12 21:50:00','selesai'),
(26,3,'laporan/26/tiba_51.jpg','2026-11-15 09:18:00','tiba_tkp'),
(26,3,'laporan/26/selesai_52.jpg','2026-11-15 10:04:00','selesai'),
(27,3,'laporan/27/tiba_53.jpg','2026-11-18 10:25:00','tiba_tkp'),
(27,3,'laporan/27/selesai_54.jpg','2026-11-18 10:58:00','selesai'),
(28,3,'laporan/28/tiba_55.jpg','2026-11-21 12:31:00','tiba_tkp'),
(28,3,'laporan/28/selesai_56.jpg','2026-11-21 13:16:00','selesai'),
(29,1,'laporan/29/tiba_57.jpg','2026-11-24 14:58:00','tiba_tkp'),
(29,1,'laporan/29/selesai_58.jpg','2026-11-24 16:11:00','selesai'),
(30,2,'laporan/30/tiba_59.jpg','2026-11-27 11:53:00','tiba_tkp'),
(30,2,'laporan/30/selesai_60.jpg','2026-11-27 12:09:00','selesai'),
(31,2,'laporan/31/tiba_61.jpg','2026-11-30 12:59:00','tiba_tkp'),
(31,2,'laporan/31/selesai_62.jpg','2026-11-30 14:17:00','selesai'),
(32,1,'laporan/32/tiba_63.jpg','2026-12-03 17:20:00','tiba_tkp'),
(32,1,'laporan/32/selesai_64.jpg','2026-12-03 17:42:00','selesai'),
(33,3,'laporan/33/tiba_65.jpg','2026-12-06 18:52:00','tiba_tkp'),
(33,3,'laporan/33/selesai_66.jpg','2026-12-06 19:33:00','selesai'),
(34,2,'laporan/34/tiba_67.jpg','2026-12-10 14:26:00','tiba_tkp'),
(34,2,'laporan/34/selesai_68.jpg','2026-12-10 14:58:00','selesai'),
(35,3,'laporan/35/tiba_69.jpg','2026-12-11 15:54:00','tiba_tkp'),
(35,3,'laporan/35/selesai_70.jpg','2026-12-11 16:40:00','selesai'),
(36,3,'laporan/36/tiba_71.jpg','2026-12-12 07:42:00','tiba_tkp'),
(36,3,'laporan/36/selesai_72.jpg','2026-12-12 08:47:00','selesai'),
(37,1,'laporan/37/tiba_73.jpg','2026-12-13 08:24:00','tiba_tkp'),
(37,1,'laporan/37/selesai_74.jpg','2026-12-13 09:20:00','selesai'),
(38,3,'laporan/38/tiba_75.jpg','2026-12-14 09:44:00','tiba_tkp');
INSERT INTO riwayat_status (id_laporan,status_lama,status_baru,waktu_perubahan,id_pengguna_pengubah,catatan) VALUES
(1,NULL,'baru','2026-09-01 10:38:00',3,NULL),
(1,'baru','menuju_tkp','2026-09-01 10:40:00',3,NULL),
(1,'menuju_tkp','ditangani','2026-09-01 10:50:00',3,NULL),
(1,'ditangani','menunggu_approval','2026-09-01 11:18:00',3,NULL),
(1,'menunggu_approval','disetujui_supervisor','2026-09-01 16:18:00',8,'Disetujui tahap 1'),
(1,'disetujui_supervisor','selesai','2026-09-01 21:18:00',9,'Disetujui tahap akhir'),
(2,NULL,'baru','2026-09-04 14:58:00',3,NULL),
(2,'baru','menuju_tkp','2026-09-04 15:00:00',3,NULL),
(2,'menuju_tkp','ditangani','2026-09-04 15:23:00',3,NULL),
(2,'ditangani','menunggu_approval','2026-09-04 16:46:00',3,NULL),
(2,'menunggu_approval','disetujui_supervisor','2026-09-04 21:46:00',8,'Disetujui tahap 1'),
(2,'disetujui_supervisor','selesai','2026-09-04 23:46:00',9,'Disetujui tahap akhir'),
(3,NULL,'baru','2026-09-07 12:58:00',1,NULL),
(3,'baru','menuju_tkp','2026-09-07 13:00:00',1,NULL),
(3,'menuju_tkp','ditangani','2026-09-07 13:35:00',1,NULL),
(3,'ditangani','menunggu_approval','2026-09-07 14:47:00',1,NULL),
(3,'menunggu_approval','disetujui_supervisor','2026-09-07 15:47:00',7,'Disetujui tahap 1'),
(3,'disetujui_supervisor','selesai','2026-09-08 01:47:00',9,'Disetujui tahap akhir'),
(4,NULL,'baru','2026-09-10 14:40:00',2,NULL),
(4,'baru','menuju_tkp','2026-09-10 14:42:00',2,NULL),
(4,'menuju_tkp','ditangani','2026-09-10 14:59:00',2,NULL),
(4,'ditangani','menunggu_approval','2026-09-10 15:17:00',2,NULL),
(4,'menunggu_approval','disetujui_supervisor','2026-09-10 17:17:00',7,'Disetujui tahap 1'),
(4,'disetujui_supervisor','selesai','2026-09-10 20:17:00',9,'Disetujui tahap akhir'),
(5,NULL,'baru','2026-09-13 13:44:00',2,NULL),
(5,'baru','menuju_tkp','2026-09-13 13:46:00',2,NULL),
(5,'menuju_tkp','ditangani','2026-09-13 14:22:00',2,NULL),
(5,'ditangani','menunggu_approval','2026-09-13 15:23:00',2,NULL),
(5,'menunggu_approval','disetujui_supervisor','2026-09-13 16:23:00',7,'Disetujui tahap 1'),
(5,'disetujui_supervisor','selesai','2026-09-14 03:23:00',9,'Disetujui tahap akhir'),
(6,NULL,'baru','2026-09-16 15:59:00',3,NULL),
(6,'baru','menuju_tkp','2026-09-16 16:01:00',3,NULL),
(6,'menuju_tkp','ditangani','2026-09-16 16:05:00',3,NULL),
(6,'ditangani','menunggu_approval','2026-09-16 16:57:00',3,NULL),
(6,'menunggu_approval','disetujui_supervisor','2026-09-16 20:57:00',7,'Disetujui tahap 1'),
(6,'disetujui_supervisor','selesai','2026-09-17 02:57:00',9,'Disetujui tahap akhir'),
(7,NULL,'baru','2026-09-19 08:01:00',3,NULL),
(7,'baru','menuju_tkp','2026-09-19 08:03:00',3,NULL),
(7,'menuju_tkp','ditangani','2026-09-19 08:15:00',3,NULL),
(7,'ditangani','menunggu_approval','2026-09-19 09:35:00',3,NULL),
(7,'menunggu_approval','disetujui_supervisor','2026-09-19 10:35:00',7,'Disetujui tahap 1'),
(7,'disetujui_supervisor','selesai','2026-09-19 14:35:00',9,'Disetujui tahap akhir'),
(8,NULL,'baru','2026-09-22 16:16:00',3,NULL),
(8,'baru','menuju_tkp','2026-09-22 16:18:00',3,NULL),
(8,'menuju_tkp','ditangani','2026-09-22 16:57:00',3,NULL),
(8,'ditangani','menunggu_approval','2026-09-22 17:23:00',3,NULL),
(8,'menunggu_approval','disetujui_supervisor','2026-09-22 21:23:00',8,'Disetujui tahap 1'),
(8,'disetujui_supervisor','selesai','2026-09-23 00:23:00',9,'Disetujui tahap akhir'),
(9,NULL,'baru','2026-09-25 14:14:00',3,NULL),
(9,'baru','menuju_tkp','2026-09-25 14:16:00',3,NULL),
(9,'menuju_tkp','ditangani','2026-09-25 14:31:00',3,NULL),
(9,'ditangani','menunggu_approval','2026-09-25 15:34:00',3,NULL),
(9,'menunggu_approval','disetujui_supervisor','2026-09-25 17:34:00',7,'Disetujui tahap 1'),
(9,'disetujui_supervisor','selesai','2026-09-26 06:34:00',9,'Disetujui tahap akhir'),
(10,NULL,'baru','2026-09-28 19:59:00',2,NULL),
(10,'baru','menuju_tkp','2026-09-28 20:01:00',2,NULL),
(10,'menuju_tkp','ditangani','2026-09-28 20:16:00',2,NULL),
(10,'ditangani','menunggu_approval','2026-09-28 20:56:00',2,NULL),
(10,'menunggu_approval','disetujui_supervisor','2026-09-28 22:56:00',7,'Disetujui tahap 1'),
(10,'disetujui_supervisor','selesai','2026-09-29 11:56:00',9,'Disetujui tahap akhir'),
(11,NULL,'baru','2026-10-01 10:01:00',3,NULL),
(11,'baru','menuju_tkp','2026-10-01 10:03:00',3,NULL),
(11,'menuju_tkp','ditangani','2026-10-01 10:33:00',3,NULL),
(11,'ditangani','menunggu_approval','2026-10-01 11:00:00',3,NULL),
(11,'menunggu_approval','disetujui_supervisor','2026-10-01 15:00:00',7,'Disetujui tahap 1'),
(11,'disetujui_supervisor','selesai','2026-10-02 01:00:00',9,'Disetujui tahap akhir'),
(12,NULL,'baru','2026-10-04 16:22:00',1,NULL),
(12,'baru','menuju_tkp','2026-10-04 16:24:00',1,NULL),
(12,'menuju_tkp','ditangani','2026-10-04 17:05:00',1,NULL),
(12,'ditangani','menunggu_approval','2026-10-04 18:26:00',1,NULL),
(12,'menunggu_approval','disetujui_supervisor','2026-10-04 21:26:00',7,'Disetujui tahap 1'),
(12,'disetujui_supervisor','selesai','2026-10-05 02:26:00',9,'Disetujui tahap akhir'),
(13,NULL,'baru','2026-10-07 10:19:00',2,NULL),
(13,'baru','menuju_tkp','2026-10-07 10:21:00',2,NULL),
(13,'menuju_tkp','ditangani','2026-10-07 10:34:00',2,NULL),
(13,'ditangani','menunggu_approval','2026-10-07 11:30:00',2,NULL),
(13,'menunggu_approval','disetujui_supervisor','2026-10-07 16:30:00',7,'Disetujui tahap 1'),
(13,'disetujui_supervisor','selesai','2026-10-08 01:30:00',9,'Disetujui tahap akhir'),
(14,NULL,'baru','2026-10-10 11:14:00',3,NULL),
(14,'baru','menuju_tkp','2026-10-10 11:16:00',3,NULL),
(14,'menuju_tkp','ditangani','2026-10-10 11:45:00',3,NULL),
(14,'ditangani','menunggu_approval','2026-10-10 11:57:00',3,NULL),
(14,'menunggu_approval','disetujui_supervisor','2026-10-10 12:57:00',7,'Disetujui tahap 1'),
(14,'disetujui_supervisor','selesai','2026-10-11 06:57:00',9,'Disetujui tahap akhir'),
(15,NULL,'baru','2026-10-13 19:49:00',2,NULL),
(15,'baru','menuju_tkp','2026-10-13 19:51:00',2,NULL),
(15,'menuju_tkp','ditangani','2026-10-13 20:06:00',2,NULL),
(15,'ditangani','menunggu_approval','2026-10-13 21:05:00',2,NULL),
(15,'menunggu_approval','ditolak','2026-10-13 22:05:00',8,'Foto selesai tidak sesuai lokasi'),
(16,NULL,'baru','2026-10-16 08:59:00',3,NULL),
(16,'baru','menuju_tkp','2026-10-16 09:01:00',3,NULL),
(16,'menuju_tkp','ditangani','2026-10-16 09:20:00',3,NULL),
(16,'ditangani','menunggu_approval','2026-10-16 10:21:00',3,NULL),
(16,'menunggu_approval','disetujui_supervisor','2026-10-16 13:21:00',8,'Disetujui tahap 1'),
(16,'disetujui_supervisor','selesai','2026-10-17 06:21:00',9,'Disetujui tahap akhir'),
(17,NULL,'baru','2026-10-19 15:12:00',3,NULL),
(17,'baru','menuju_tkp','2026-10-19 15:14:00',3,NULL),
(17,'menuju_tkp','ditangani','2026-10-19 15:48:00',3,NULL),
(17,'ditangani','menunggu_approval','2026-10-19 17:18:00',3,NULL),
(17,'menunggu_approval','disetujui_supervisor','2026-10-19 20:18:00',8,'Disetujui tahap 1'),
(17,'disetujui_supervisor','selesai','2026-10-20 11:18:00',9,'Disetujui tahap akhir'),
(18,NULL,'baru','2026-10-22 08:39:00',4,NULL),
(18,'baru','menuju_tkp','2026-10-22 08:41:00',4,NULL),
(18,'menuju_tkp','ditangani','2026-10-22 09:04:00',4,NULL),
(18,'ditangani','menunggu_approval','2026-10-22 09:19:00',4,NULL),
(18,'menunggu_approval','disetujui_supervisor','2026-10-22 14:19:00',7,'Disetujui tahap 1'),
(18,'disetujui_supervisor','selesai','2026-10-23 05:19:00',9,'Disetujui tahap akhir'),
(19,NULL,'baru','2026-10-25 18:46:00',2,NULL),
(19,'baru','menuju_tkp','2026-10-25 18:48:00',2,NULL),
(19,'menuju_tkp','ditangani','2026-10-25 19:23:00',2,NULL),
(19,'ditangani','menunggu_approval','2026-10-25 19:53:00',2,NULL),
(19,'menunggu_approval','ditolak','2026-10-25 20:53:00',7,'Foto selesai tidak sesuai lokasi'),
(20,NULL,'baru','2026-10-28 08:39:00',2,NULL),
(20,'baru','menuju_tkp','2026-10-28 08:41:00',2,NULL),
(20,'menuju_tkp','ditangani','2026-10-28 08:47:00',2,NULL),
(20,'ditangani','menunggu_approval','2026-10-28 09:06:00',2,NULL),
(20,'menunggu_approval','disetujui_supervisor','2026-10-28 12:06:00',7,'Disetujui tahap 1'),
(20,'disetujui_supervisor','selesai','2026-10-29 08:06:00',9,'Disetujui tahap akhir'),
(21,NULL,'baru','2026-10-31 08:09:00',3,NULL),
(21,'baru','menuju_tkp','2026-10-31 08:11:00',3,NULL),
(21,'menuju_tkp','ditangani','2026-10-31 08:17:00',3,NULL),
(21,'ditangani','menunggu_approval','2026-10-31 08:43:00',3,NULL),
(21,'menunggu_approval','disetujui_supervisor','2026-10-31 10:43:00',8,'Disetujui tahap 1'),
(21,'disetujui_supervisor','selesai','2026-10-31 16:43:00',9,'Disetujui tahap akhir'),
(22,NULL,'baru','2026-11-03 13:29:00',3,NULL),
(22,'baru','menuju_tkp','2026-11-03 13:31:00',3,NULL),
(22,'menuju_tkp','ditangani','2026-11-03 13:45:00',3,NULL),
(22,'ditangani','menunggu_approval','2026-11-03 15:19:00',3,NULL),
(22,'menunggu_approval','disetujui_supervisor','2026-11-03 17:19:00',8,'Disetujui tahap 1'),
(22,'disetujui_supervisor','selesai','2026-11-04 03:19:00',9,'Disetujui tahap akhir'),
(23,NULL,'baru','2026-11-06 17:49:00',3,NULL),
(23,'baru','menuju_tkp','2026-11-06 17:51:00',3,NULL),
(23,'menuju_tkp','ditangani','2026-11-06 18:31:00',3,NULL),
(23,'ditangani','menunggu_approval','2026-11-06 19:26:00',3,NULL),
(23,'menunggu_approval','disetujui_supervisor','2026-11-06 23:26:00',8,'Disetujui tahap 1'),
(23,'disetujui_supervisor','selesai','2026-11-07 01:26:00',9,'Disetujui tahap akhir'),
(24,NULL,'baru','2026-11-09 06:30:00',4,NULL),
(24,'baru','menuju_tkp','2026-11-09 06:32:00',4,NULL),
(24,'menuju_tkp','ditangani','2026-11-09 06:39:00',4,NULL),
(24,'ditangani','menunggu_approval','2026-11-09 07:14:00',4,NULL),
(24,'menunggu_approval','disetujui_supervisor','2026-11-09 09:14:00',7,'Disetujui tahap 1'),
(24,'disetujui_supervisor','selesai','2026-11-10 04:14:00',9,'Disetujui tahap akhir'),
(25,NULL,'baru','2026-11-12 19:45:00',1,NULL),
(25,'baru','menuju_tkp','2026-11-12 19:47:00',1,NULL),
(25,'menuju_tkp','ditangani','2026-11-12 20:28:00',1,NULL),
(25,'ditangani','menunggu_approval','2026-11-12 21:50:00',1,NULL),
(25,'menunggu_approval','disetujui_supervisor','2026-11-13 01:50:00',8,'Disetujui tahap 1'),
(25,'disetujui_supervisor','selesai','2026-11-13 04:50:00',9,'Disetujui tahap akhir'),
(26,NULL,'baru','2026-11-15 09:03:00',3,NULL),
(26,'baru','menuju_tkp','2026-11-15 09:05:00',3,NULL),
(26,'menuju_tkp','ditangani','2026-11-15 09:18:00',3,NULL),
(26,'ditangani','menunggu_approval','2026-11-15 10:04:00',3,NULL),
(26,'menunggu_approval','disetujui_supervisor','2026-11-15 15:04:00',7,'Disetujui tahap 1'),
(26,'disetujui_supervisor','selesai','2026-11-16 02:04:00',9,'Disetujui tahap akhir'),
(27,NULL,'baru','2026-11-18 10:03:00',3,NULL),
(27,'baru','menuju_tkp','2026-11-18 10:05:00',3,NULL),
(27,'menuju_tkp','ditangani','2026-11-18 10:25:00',3,NULL),
(27,'ditangani','menunggu_approval','2026-11-18 10:58:00',3,NULL),
(27,'menunggu_approval','disetujui_supervisor','2026-11-18 14:58:00',8,'Disetujui tahap 1'),
(27,'disetujui_supervisor','selesai','2026-11-19 09:58:00',9,'Disetujui tahap akhir'),
(28,NULL,'baru','2026-11-21 12:15:00',3,NULL),
(28,'baru','menuju_tkp','2026-11-21 12:17:00',3,NULL),
(28,'menuju_tkp','ditangani','2026-11-21 12:31:00',3,NULL),
(28,'ditangani','menunggu_approval','2026-11-21 13:16:00',3,NULL),
(28,'menunggu_approval','disetujui_supervisor','2026-11-21 18:16:00',8,'Disetujui tahap 1'),
(28,'disetujui_supervisor','selesai','2026-11-21 23:16:00',9,'Disetujui tahap akhir'),
(29,NULL,'baru','2026-11-24 14:33:00',1,NULL),
(29,'baru','menuju_tkp','2026-11-24 14:35:00',1,NULL),
(29,'menuju_tkp','ditangani','2026-11-24 14:58:00',1,NULL),
(29,'ditangani','menunggu_approval','2026-11-24 16:11:00',1,NULL),
(29,'menunggu_approval','disetujui_supervisor','2026-11-24 18:11:00',8,'Disetujui tahap 1'),
(29,'disetujui_supervisor','selesai','2026-11-25 10:11:00',9,'Disetujui tahap akhir'),
(30,NULL,'baru','2026-11-27 11:30:00',2,NULL),
(30,'baru','menuju_tkp','2026-11-27 11:32:00',2,NULL),
(30,'menuju_tkp','ditangani','2026-11-27 11:53:00',2,NULL),
(30,'ditangani','menunggu_approval','2026-11-27 12:09:00',2,NULL),
(30,'menunggu_approval','disetujui_supervisor','2026-11-27 13:09:00',7,'Disetujui tahap 1'),
(30,'disetujui_supervisor','selesai','2026-11-27 18:09:00',9,'Disetujui tahap akhir'),
(31,NULL,'baru','2026-11-30 12:44:00',2,NULL),
(31,'baru','menuju_tkp','2026-11-30 12:46:00',2,NULL),
(31,'menuju_tkp','ditangani','2026-11-30 12:59:00',2,NULL),
(31,'ditangani','menunggu_approval','2026-11-30 14:17:00',2,NULL),
(31,'menunggu_approval','disetujui_supervisor','2026-11-30 17:17:00',8,'Disetujui tahap 1'),
(31,'disetujui_supervisor','selesai','2026-11-30 19:17:00',9,'Disetujui tahap akhir'),
(32,NULL,'baru','2026-12-03 17:12:00',1,NULL),
(32,'baru','menuju_tkp','2026-12-03 17:14:00',1,NULL),
(32,'menuju_tkp','ditangani','2026-12-03 17:20:00',1,NULL),
(32,'ditangani','menunggu_approval','2026-12-03 17:42:00',1,NULL),
(32,'menunggu_approval','disetujui_supervisor','2026-12-03 22:42:00',8,'Disetujui tahap 1'),
(32,'disetujui_supervisor','selesai','2026-12-04 12:42:00',9,'Disetujui tahap akhir'),
(33,NULL,'baru','2026-12-06 18:13:00',3,NULL),
(33,'baru','menuju_tkp','2026-12-06 18:15:00',3,NULL),
(33,'menuju_tkp','ditangani','2026-12-06 18:52:00',3,NULL),
(33,'ditangani','menunggu_approval','2026-12-06 19:33:00',3,NULL),
(33,'menunggu_approval','disetujui_supervisor','2026-12-06 23:33:00',7,'Disetujui tahap 1'),
(33,'disetujui_supervisor','selesai','2026-12-07 18:33:00',9,'Disetujui tahap akhir'),
(34,NULL,'baru','2026-12-10 14:19:00',2,NULL),
(34,'baru','menuju_tkp','2026-12-10 14:21:00',2,NULL),
(34,'menuju_tkp','ditangani','2026-12-10 14:26:00',2,NULL),
(34,'ditangani','menunggu_approval','2026-12-10 14:58:00',2,NULL),
(34,'menunggu_approval','disetujui_supervisor','2026-12-10 15:58:00',8,'Disetujui tahap 1'),
(35,NULL,'baru','2026-12-11 15:47:00',3,NULL),
(35,'baru','menuju_tkp','2026-12-11 15:49:00',3,NULL),
(35,'menuju_tkp','ditangani','2026-12-11 15:54:00',3,NULL),
(35,'ditangani','menunggu_approval','2026-12-11 16:40:00',3,NULL),
(36,NULL,'baru','2026-12-12 07:22:00',3,NULL),
(36,'baru','menuju_tkp','2026-12-12 07:24:00',3,NULL),
(36,'menuju_tkp','ditangani','2026-12-12 07:42:00',3,NULL),
(36,'ditangani','menunggu_approval','2026-12-12 08:47:00',3,NULL),
(36,'menunggu_approval','disetujui_supervisor','2026-12-12 13:47:00',8,'Disetujui tahap 1'),
(37,NULL,'baru','2026-12-13 08:08:00',1,NULL),
(37,'baru','menuju_tkp','2026-12-13 08:10:00',1,NULL),
(37,'menuju_tkp','ditangani','2026-12-13 08:24:00',1,NULL),
(37,'ditangani','menunggu_approval','2026-12-13 09:20:00',1,NULL),
(38,NULL,'baru','2026-12-14 09:26:00',3,NULL),
(38,'baru','menuju_tkp','2026-12-14 09:28:00',3,NULL),
(38,'menuju_tkp','ditangani','2026-12-14 09:44:00',3,NULL),
(39,NULL,'baru','2026-12-15 10:10:00',1,NULL),
(39,'baru','menuju_tkp','2026-12-15 10:12:00',1,NULL),
(40,NULL,'baru','2026-12-16 11:57:00',2,NULL);
INSERT INTO approval (id_laporan,id_pengguna_penyetuju,tahap,keputusan,catatan,waktu_keputusan) VALUES
(1,8,1,'disetujui',NULL,'2026-09-01 16:18:00'),
(1,9,2,'disetujui',NULL,'2026-09-01 21:18:00'),
(2,8,1,'disetujui',NULL,'2026-09-04 21:46:00'),
(2,9,2,'disetujui',NULL,'2026-09-04 23:46:00'),
(3,7,1,'disetujui',NULL,'2026-09-07 15:47:00'),
(3,9,2,'disetujui',NULL,'2026-09-08 01:47:00'),
(4,7,1,'disetujui',NULL,'2026-09-10 17:17:00'),
(4,9,2,'disetujui',NULL,'2026-09-10 20:17:00'),
(5,7,1,'disetujui',NULL,'2026-09-13 16:23:00'),
(5,9,2,'disetujui',NULL,'2026-09-14 03:23:00'),
(6,7,1,'disetujui',NULL,'2026-09-16 20:57:00'),
(6,9,2,'disetujui',NULL,'2026-09-17 02:57:00'),
(7,7,1,'disetujui',NULL,'2026-09-19 10:35:00'),
(7,9,2,'disetujui',NULL,'2026-09-19 14:35:00'),
(8,8,1,'disetujui',NULL,'2026-09-22 21:23:00'),
(8,9,2,'disetujui',NULL,'2026-09-23 00:23:00'),
(9,7,1,'disetujui',NULL,'2026-09-25 17:34:00'),
(9,9,2,'disetujui',NULL,'2026-09-26 06:34:00'),
(10,7,1,'disetujui',NULL,'2026-09-28 22:56:00'),
(10,9,2,'disetujui',NULL,'2026-09-29 11:56:00'),
(11,7,1,'disetujui',NULL,'2026-10-01 15:00:00'),
(11,9,2,'disetujui',NULL,'2026-10-02 01:00:00'),
(12,7,1,'disetujui',NULL,'2026-10-04 21:26:00'),
(12,9,2,'disetujui',NULL,'2026-10-05 02:26:00'),
(13,7,1,'disetujui',NULL,'2026-10-07 16:30:00'),
(13,9,2,'disetujui',NULL,'2026-10-08 01:30:00'),
(14,7,1,'disetujui',NULL,'2026-10-10 12:57:00'),
(14,9,2,'disetujui',NULL,'2026-10-11 06:57:00'),
(15,8,1,'ditolak','Foto selesai tidak sesuai lokasi','2026-10-13 22:05:00'),
(16,8,1,'disetujui',NULL,'2026-10-16 13:21:00'),
(16,9,2,'disetujui',NULL,'2026-10-17 06:21:00'),
(17,8,1,'disetujui',NULL,'2026-10-19 20:18:00'),
(17,9,2,'disetujui',NULL,'2026-10-20 11:18:00'),
(18,7,1,'disetujui',NULL,'2026-10-22 14:19:00'),
(18,9,2,'disetujui',NULL,'2026-10-23 05:19:00'),
(19,7,1,'ditolak','Foto selesai tidak sesuai lokasi','2026-10-25 20:53:00'),
(20,7,1,'disetujui',NULL,'2026-10-28 12:06:00'),
(20,9,2,'disetujui',NULL,'2026-10-29 08:06:00'),
(21,8,1,'disetujui',NULL,'2026-10-31 10:43:00'),
(21,9,2,'disetujui',NULL,'2026-10-31 16:43:00'),
(22,8,1,'disetujui',NULL,'2026-11-03 17:19:00'),
(22,9,2,'disetujui',NULL,'2026-11-04 03:19:00'),
(23,8,1,'disetujui',NULL,'2026-11-06 23:26:00'),
(23,9,2,'disetujui',NULL,'2026-11-07 01:26:00'),
(24,7,1,'disetujui',NULL,'2026-11-09 09:14:00'),
(24,9,2,'disetujui',NULL,'2026-11-10 04:14:00'),
(25,8,1,'disetujui',NULL,'2026-11-13 01:50:00'),
(25,9,2,'disetujui',NULL,'2026-11-13 04:50:00'),
(26,7,1,'disetujui',NULL,'2026-11-15 15:04:00'),
(26,9,2,'disetujui',NULL,'2026-11-16 02:04:00'),
(27,8,1,'disetujui',NULL,'2026-11-18 14:58:00'),
(27,9,2,'disetujui',NULL,'2026-11-19 09:58:00'),
(28,8,1,'disetujui',NULL,'2026-11-21 18:16:00'),
(28,9,2,'disetujui',NULL,'2026-11-21 23:16:00'),
(29,8,1,'disetujui',NULL,'2026-11-24 18:11:00'),
(29,9,2,'disetujui',NULL,'2026-11-25 10:11:00'),
(30,7,1,'disetujui',NULL,'2026-11-27 13:09:00'),
(30,9,2,'disetujui',NULL,'2026-11-27 18:09:00'),
(31,8,1,'disetujui',NULL,'2026-11-30 17:17:00'),
(31,9,2,'disetujui',NULL,'2026-11-30 19:17:00'),
(32,8,1,'disetujui',NULL,'2026-12-03 22:42:00'),
(32,9,2,'disetujui',NULL,'2026-12-04 12:42:00'),
(33,7,1,'disetujui',NULL,'2026-12-06 23:33:00'),
(33,9,2,'disetujui',NULL,'2026-12-07 18:33:00'),
(34,8,1,'disetujui',NULL,'2026-12-10 15:58:00'),
(36,8,1,'disetujui',NULL,'2026-12-12 13:47:00');
SELECT setval(pg_get_serial_sequence('tol.role','id_role'), (SELECT MAX(id_role) FROM tol.role));
SELECT setval(pg_get_serial_sequence('tol.pengguna','id_pengguna'), (SELECT MAX(id_pengguna) FROM tol.pengguna));
SELECT setval(pg_get_serial_sequence('tol.kategori_kejadian','id_kategori'), (SELECT MAX(id_kategori) FROM tol.kategori_kejadian));
SELECT setval(pg_get_serial_sequence('tol.unit_petugas','id_unit'), (SELECT MAX(id_unit) FROM tol.unit_petugas));
SELECT setval(pg_get_serial_sequence('tol.laporan_kejadian','id_laporan'), (SELECT MAX(id_laporan) FROM tol.laporan_kejadian));
COMMIT;

-- ================= 03_functions_triggers.sql =================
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

-- ================= 04_views.sql =================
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

-- ================= 07_index_optimasi.sql =================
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

-- ================= 09_smoke_test.sql =================
-- 09_smoke_test.sql : semua baris harus berstatus LULUS
SET search_path TO tol, public;
SELECT cek, aktual, harapan, CASE WHEN aktual = harapan THEN 'LULUS' ELSE 'GAGAL' END AS hasil FROM (
  SELECT 1 AS urut, 'jumlah tabel' AS cek,
         (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='tol' AND table_type='BASE TABLE') AS aktual, 10 AS harapan
  UNION ALL SELECT 2, 'jumlah view', (SELECT COUNT(*) FROM information_schema.views WHERE table_schema='tol'), 4
  UNION ALL SELECT 3, 'jumlah trigger', (SELECT COUNT(*) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid
         JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='tol' AND NOT t.tgisinternal), 11
  UNION ALL SELECT 4, 'jumlah function', (SELECT COUNT(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
         WHERE n.nspname='tol' AND p.proname <> 'fn_id_pengguna_saya'), 15
  UNION ALL SELECT 5, 'foreign key', (SELECT COUNT(*) FROM information_schema.table_constraints
         WHERE table_schema='tol' AND constraint_type='FOREIGN KEY'), 12
  UNION ALL SELECT 6, 'baris laporan_kejadian', (SELECT COUNT(*) FROM laporan_kejadian), 40
  UNION ALL SELECT 7, 'baris riwayat_status', (SELECT COUNT(*) FROM riwayat_status), 220
  UNION ALL SELECT 8, 'baris approval', (SELECT COUNT(*) FROM approval), 66
  UNION ALL SELECT 9, 'respon time tidak konsisten', (SELECT COUNT(*) FROM laporan_kejadian
         WHERE respon_time_menit IS DISTINCT FROM ROUND(EXTRACT(EPOCH FROM (waktu_tiba_tkp - waktu_lapor))/60.0, 2)), 0
  UNION ALL SELECT 10, 'status akhir beda dengan riwayat', (SELECT COUNT(*) FROM laporan_kejadian l
         WHERE l.status_laporan <> (SELECT r.status_baru FROM riwayat_status r WHERE r.id_laporan = l.id_laporan
                                     ORDER BY r.waktu_perubahan DESC, r.id_riwayat DESC LIMIT 1)), 0
  UNION ALL SELECT 11, 'status unit bertugas tidak konsisten', (SELECT COUNT(*) FROM unit_petugas u
         WHERE (u.status_unit = 'bertugas') <> EXISTS (SELECT 1 FROM penanganan_laporan p JOIN laporan_kejadian l USING (id_laporan)
                WHERE p.id_unit = u.id_unit AND l.status_laporan IN ('menuju_tkp','ditangani'))), 0
  UNION ALL SELECT 12, 'laporan selesai tanpa 2 approval', (SELECT COUNT(*) FROM laporan_kejadian l
         WHERE l.status_laporan = 'selesai' AND (SELECT COUNT(*) FROM approval a
               WHERE a.id_laporan = l.id_laporan AND a.keputusan = 'disetujui') <> 2), 0
) x ORDER BY urut;
