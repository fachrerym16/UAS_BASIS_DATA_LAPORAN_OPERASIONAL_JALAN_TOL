# D10 – Test Plan, Hasil Test Case, Kontrol Akses, dan Recovery

## 21. Test Plan

| Item             | Ketentuan                                                                                                  |
|------------------|------------------------------------------------------------------------------------------------------------|
| Area             | Constraint, relasi, DML, DQL, transaksi, view, trigger, exception, cursor, keamanan, integritas, pemulihan |
| Dasar            | Kebutuhan informasi (KI) dan aturan bisnis (BR) pada matriks keterlacakan                                  |
| Strategi         | Setiap test case dimulai dari pemasangan bersih (install.sql + 08_keamanan.sql)                            |
| Kriteria masuk   | Pemasangan dan smoke test lulus                                                                            |
| Kriteria keluar  | Seluruh test case PASS                                                                                     |
| Test negatif     | Lulus bila muncul SQLSTATE yang diharapkan dan, bila diverifikasi, data tidak berubah                      |
| Lingkungan       | PostgreSQL 16.15, Linux; ulang pemasangan dan smoke test di Supabase (Lampiran E)                          |
| Cara menjalankan | Skrip run_tests.py (disertakan) menjalankan psql per test case sebagai akun yang ditentukan                |

| Area       | Positif | Negatif | PASS | Total |
|------------|---------|---------|------|-------|
| Constraint | 1       | 10      | 11   | 11    |
| Relasi     | 2       | 4       | 6    | 6     |
| DML        | 3       | 2       | 5    | 5     |
| DQL        | 5       | 1       | 6    | 6     |
| Transaksi  | 3       | 2       | 5    | 5     |
| View       | 3       | 5       | 8    | 8     |
| Trigger    | 3       | 11      | 14   | 14    |
| Exception  | 0       | 6       | 6    | 6     |
| Cursor     | 3       | 0       | 3    | 3     |
| Keamanan   | 4       | 10      | 14   | 14    |
| Integritas | 2       | 1       | 3    | 3     |
| Pemulihan  | 2       | 0       | 2    | 2     |
| Jumlah     | 31      | 52      | 83   | 83    |

## 22. Hasil Test Case Database

#### Constraint

| ID    | Jenis   | Langkah                                          | Expected                                    | Actual                                                                                                                      | Status |
|-------|---------|--------------------------------------------------|---------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------|--------|
| CN-01 | Positif | Tambah pengguna valid                            | 1 baris bertambah                           | Tanpa error; verifikasi: 11                                                                                                 | PASS   |
| CN-02 | Negatif | Username duplikat                                | Ditolak UNIQUE (23505)                      | ERROR 23505: duplicate key value violates unique constraint "uq_pengguna_username"; verifikasi: 10                          | PASS   |
| CN-03 | Negatif | Format lokasi_km salah (16.5)                    | Ditolak CHECK ck_laporan_km (23514)         | ERROR 23514: new row for relation "laporan_kejadian" violates check constraint "ck_laporan_km"                              | PASS   |
| CN-04 | Negatif | Jalur selain A/B                                 | Ditolak CHECK ck_laporan_jalur (23514)      | ERROR 23514: new row for relation "laporan_kejadian" violates check constraint "ck_laporan_jalur"                           | PASS   |
| CN-05 | Negatif | Uraian kejadian NULL                             | Ditolak NOT NULL (23502)                    | ERROR 23502: null value in column "uraian_kejadian" of relation "laporan_kejadian" violates not-null constraint             | PASS   |
| CN-06 | Negatif | Golongan kendaraan VI                            | Ditolak CHECK ck_kendaraan_golongan (23514) | ERROR 23514: new row for relation "kendaraan_terlibat" violates check constraint "ck_kendaraan_golongan"                    | PASS   |
| CN-07 | Negatif | Waktu selesai lebih awal dari waktu tiba         | Ditolak CHECK ck_laporan_selesai (23514)    | ERROR 23514: new row for relation "laporan_kejadian" violates check constraint "ck_laporan_selesai"; verifikasi: t          | PASS   |
| CN-08 | Negatif | Mengisi respon_time_menit secara manual          | Ditolak (kolom generated) (428C9)           | ERROR 428C9: column "respon_time_menit" can only be updated to DEFAULT                                                      | PASS   |
| CN-09 | Negatif | Unit yang sama dua kali pada satu laporan        | Ditolak PRIMARY KEY komposit (23505)        | ERROR 23505: duplicate key value violates unique constraint "pk_penanganan"; verifikasi: 2                                  | PASS   |
| CN-10 | Negatif | Penolakan approval tanpa catatan                 | Ditolak CHECK ck_approval_catatan (23514)   | ERROR 23514: new row for relation "approval" violates check constraint "ck_approval_catatan"; verifikasi: menunggu_approval | PASS   |
| CN-11 | Negatif | Format username tidak valid (spasi, huruf besar) | Ditolak CHECK ck_pengguna_username (23514)  | ERROR 23514: new row for relation "pengguna" violates check constraint "ck_pengguna_username"                               | PASS   |

#### Relasi

| ID    | Jenis   | Langkah                                           | Expected                           | Actual                                                                                                                                             | Status |
|-------|---------|---------------------------------------------------|------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------|--------|
| RL-01 | Negatif | Laporan oleh pelapor yang tidak ada               | Ditolak FK (23503)                 | ERROR 23503: insert or update on table "laporan_kejadian" violates foreign key constraint "fk_laporan_pelapor"                                     | PASS   |
| RL-02 | Negatif | Hapus pengguna yang punya laporan                 | Ditolak ON DELETE RESTRICT (23503) | ERROR 23503: update or delete on table "pengguna" violates foreign key constraint "fk_laporan_pelapor" on table "laporan_kejadian"; verifikasi: 10 | PASS   |
| RL-03 | Negatif | Hapus kategori yang masih dipakai                 | Ditolak ON DELETE RESTRICT (23503) | ERROR 23503: update or delete on table "kategori_kejadian" violates foreign key constraint "fk_laporan_kategori" on table "laporan_kejadian"       | PASS   |
| RL-04 | Positif | Hapus kategori yang belum dipakai                 | Terhapus                           | Tanpa error; verifikasi: 9                                                                                                                         | PASS   |
| RL-05 | Positif | Hapus laporan berstatus baru (CASCADE ke riwayat) | Laporan dan riwayatnya terhapus    | Tanpa error; verifikasi: 0 \| 0                                                                                                                    | PASS   |
| RL-06 | Negatif | Hapus laporan yang sudah selesai                  | Ditolak trigger (P0001)            | ERROR P0001: Hanya laporan berstatus baru (salah input) yang dapat dihapus; verifikasi: 40                                                         | PASS   |

#### DML

| ID    | Jenis   | Langkah                                          | Expected                           | Actual                                                                  | Status |
|-------|---------|--------------------------------------------------|------------------------------------|-------------------------------------------------------------------------|--------|
| DM-01 | Positif | INSERT laporan lewat fn_buat_laporan             | id 41, status baru, 1 riwayat      | Tanpa error; verifikasi: baru \| 1                                      | PASS   |
| DM-02 | Positif | UPDATE aman dengan WHERE dan RETURNING           | 1 baris berubah                    | Tanpa error; verifikasi: Kehabisan BBM, menunggu derek                  | PASS   |
| DM-03 | Negatif | Ubah lokasi laporan yang sudah selesai           | Ditolak trigger (terkunci) (P0001) | ERROR P0001: Detail laporan terkunci setelah diajukan untuk approval    | PASS   |
| DM-04 | Positif | DELETE aman di dalam transaksi dengan verifikasi | 1 baris terhapus                   | Tanpa error; verifikasi: 39                                             | PASS   |
| DM-05 | Negatif | INSERT laporan langsung berstatus selesai        | Ditolak trigger (P0001)            | ERROR P0001: Laporan baru harus berstatus baru tanpa waktu tiba/selesai | PASS   |

#### DQL

| ID    | Jenis   | Langkah                                          | Expected                          | Actual                                           | Status |
|-------|---------|--------------------------------------------------|-----------------------------------|--------------------------------------------------|--------|
| DQ-01 | Positif | JOIN + GROUP BY + HAVING unit \>= 5 penanganan   | 211,212,G01,G03                   | Tanpa error; output memuat 211,212,G01,G03       | PASS   |
| DQ-02 | Positif | Total view agregat = total tabel                 | Keduanya 38                       | Tanpa error; verifikasi: 38 \| 38                | PASS   |
| DQ-03 | Positif | Subquery NOT EXISTS unit belum pernah ditugaskan | A01,G04                           | Tanpa error; output memuat A01,G04               | PASS   |
| DQ-04 | Positif | Respon time otomatis = hitung manual             | selisih = 0                       | Tanpa error; output memuat 0                     | PASS   |
| DQ-05 | Negatif | Query kolom yang tidak ada                       | Error kolom tidak dikenal (42703) | ERROR 42703: column "respon_time" does not exist | PASS   |
| DQ-06 | Positif | Filter laporan tertahan \> 24 jam                | n = 4                             | Tanpa error; output memuat 4                     | PASS   |

#### Transaksi

| ID    | Jenis   | Langkah                                            | Expected                          | Actual                                                          | Status |
|-------|---------|----------------------------------------------------|-----------------------------------|-----------------------------------------------------------------|--------|
| TX-01 | Positif | BEGIN; UPDATE; COMMIT; lalu ROLLBACK               | Perubahan tetap                   | Tanpa error; verifikasi: 13+000                                 | PASS   |
| TX-02 | Positif | BEGIN; UPDATE; ROLLBACK                            | Perubahan batal                   | Tanpa error; verifikasi: 12+000                                 | PASS   |
| TX-03 | Positif | SAVEPOINT lalu ROLLBACK TO                         | Hanya perubahan pertama tersimpan | Tanpa error; verifikasi: 13+000,26+000                          | PASS   |
| TX-04 | Negatif | ROLLBACK TO savepoint yang tidak ada               | Error savepoint (3B001)           | ERROR 3B001: savepoint "tidak_ada" does not exist               | PASS   |
| TX-05 | Negatif | Transaksi gagal di tengah: laporan + unit nonaktif | Seluruh transaksi batal (P0001)   | ERROR P0001: Unit sedang bertugas atau nonaktif; verifikasi: 40 | PASS   |

#### View

| ID    | Jenis   | Langkah                                       | Expected                                                           | Actual                                                                                       | Status |
|-------|---------|-----------------------------------------------|--------------------------------------------------------------------|----------------------------------------------------------------------------------------------|--------|
| VW-01 | Positif | UPDATE melalui view sederhana                 | Tabel dasar berubah                                                | Tanpa error; verifikasi: Mesin mati di bahu jalan                                            | PASS   |
| VW-02 | Negatif | WITH CHECK OPTION: status keluar dari view    | Ditolak CHECK OPTION (44000)                                       | ERROR 44000: new row violates check option for view "v_laporan_aktif"; verifikasi: ditangani | PASS   |
| VW-03 | Negatif | UPDATE view agregat                           | View tidak updatable (55000)                                       | ERROR 55000: cannot update view "v_rekap_bulanan"                                            | PASS   |
| VW-04 | Negatif | UPDATE view join                              | View tidak updatable (55000)                                       | ERROR 55000: cannot update view "v_detail_laporan"                                           | PASS   |
| VW-05 | Negatif | WITH READ ONLY (sintaks Oracle) di PostgreSQL | Syntax error: tidak didukung (42601)                               | ERROR 42601: syntax error at or near "READ"                                                  | PASS   |
| VW-06 | Positif | CREATE lalu DROP VIEW; tabel dasar utuh       | View hilang, 8 unit tetap                                          | Tanpa error; verifikasi: 0 \| 8                                                              | PASS   |
| VW-07 | Negatif | Akun laporan mengubah view hanya-baca         | Ditolak (view tidak updatable; akun juga tanpa hak UPDATE) (55000) | ERROR 55000: cannot update view "v_kinerja_unit_readonly"                                    | PASS   |
| VW-08 | Positif | INSERT laporan baru melalui view sederhana    | Baris masuk, status baru                                           | Tanpa error; verifikasi: baru \| 1                                                           | PASS   |

#### Trigger

| ID    | Jenis   | Langkah                                                                     | Expected                                    | Actual                                                                                         | Status |
|-------|---------|-----------------------------------------------------------------------------|---------------------------------------------|------------------------------------------------------------------------------------------------|--------|
| TR-01 | Positif | Alur lengkap: tugaskan unit, berangkat, tiba, selesai, approval 2 tahap     | Laporan selesai, 6 riwayat, unit 212 siaga  | Tanpa error; verifikasi: selesai \| 6 \| siaga                                                 | PASS   |
| TR-02 | Positif | Selesai penanganan: waktu otomatis, riwayat mencatat pengubah, unit dilepas | waktu_selesai terisi, pengubah 3, G02 siaga | Tanpa error; verifikasi: t \| 3/Kendaraan sudah diderek \| siaga                               | PASS   |
| TR-03 | Negatif | Lompat status menuju_tkp ke selesai                                         | Ditolak: transisi tidak sah (P0001)         | ERROR P0001: Transisi status laporan tidak sah: menuju_tkp -\> selesai; verifikasi: menuju_tkp | PASS   |
| TR-04 | Negatif | Ubah status approval tanpa baris approval                                   | Ditolak: harus lewat approval (P0001)       | ERROR P0001: Perubahan status approval harus melalui tabel approval                            | PASS   |
| TR-05 | Negatif | Approval tahap 2 sebelum tahap 1                                            | Ditolak: urutan approval (P0001)            | ERROR P0001: Urutan approval tidak sah (status laporan: menunggu_approval); verifikasi: 0      | PASS   |
| TR-06 | Negatif | Approval tahap 1 oleh petugas operasional                                   | Ditolak: role tidak berhak (P0001)          | ERROR P0001: Penyetuju tidak memiliki role untuk approval tahap 1                              | PASS   |
| TR-07 | Negatif | Tugaskan unit nonaktif (G04)                                                | Ditolak: unit tidak siaga (P0001)           | ERROR P0001: Unit sedang bertugas atau nonaktif                                                | PASS   |
| TR-08 | Negatif | Unit utama tidak sesuai kategori (ambulans untuk gangguan)                  | Ditolak: jenis unit tidak sesuai (P0001)    | ERROR P0001: Jenis unit ambulans tidak sesuai untuk kategori gangguan_lain                     | PASS   |
| TR-09 | Negatif | Berangkat ke TKP tanpa unit utama                                           | Ditolak: belum ada unit (P0001)             | ERROR P0001: Belum ada unit utama yang ditugaskan                                              | PASS   |
| TR-10 | Negatif | Mengubah riwayat_status                                                     | Ditolak: append-only (P0001)                | ERROR P0001: Tabel riwayat_status bersifat append-only                                         | PASS   |
| TR-11 | Negatif | Menghapus approval                                                          | Ditolak: append-only (P0001)                | ERROR P0001: Tabel approval bersifat append-only; verifikasi: 66                               | PASS   |
| TR-12 | Negatif | Pengguna nonaktif membuat laporan                                           | Ditolak: pelapor tidak aktif (P0001)        | ERROR P0001: Pelapor tidak aktif atau tidak berhak membuat laporan                             | PASS   |
| TR-13 | Positif | Supervisor menolak laporan                                                  | Status ditolak, riwayat mencatat supervisor | Tanpa error; verifikasi: ditolak \| 7/Foto tidak terbaca                                       | PASS   |
| TR-14 | Negatif | Waktu lapor di masa depan                                                   | Ditolak trigger (P0001)                     | ERROR P0001: Waktu lapor tidak boleh di masa depan                                             | PASS   |

#### Exception

| ID    | Jenis   | Langkah                                        | Expected                                              | Actual                                                             | Status |
|-------|---------|------------------------------------------------|-------------------------------------------------------|--------------------------------------------------------------------|--------|
| EX-01 | Negatif | fn_buat_laporan dengan pelapor tidak terdaftar | Pesan ramah: pelapor/kategori tidak terdaftar (23503) | ERROR 23503: Pelapor atau kategori tidak terdaftar; verifikasi: 40 | PASS   |
| EX-02 | Negatif | fn_buat_laporan dengan format KM salah         | Pesan ramah: format KM/jalur (23514)                  | ERROR 23514: Format lokasi KM atau jalur tidak valid               | PASS   |
| EX-03 | Negatif | fn_tugaskan_unit duplikat (ditangkap handler)  | Pesan GAGAL tanpa error                               | Tanpa error; output memuat GAGAL; verifikasi: 2                    | PASS   |
| EX-04 | Negatif | fn_tugaskan_unit untuk kode unit tidak ada     | NO_DATA_FOUND diterjemahkan (P0002)                   | ERROR P0002: Unit X99 tidak terdaftar                              | PASS   |
| EX-05 | Negatif | fn_ubah_status untuk laporan tidak ada         | Error laporan tidak ditemukan (P0002)                 | ERROR P0002: Laporan 999 tidak ditemukan                           | PASS   |
| EX-06 | Negatif | fn_rekap_respon_unit dengan periode terbalik   | Error periode tidak valid (22023)                     | ERROR 22023: Periode tidak valid: 2026-12-31 sampai 2026-09-01     | PASS   |

#### Cursor

| ID    | Jenis   | Langkah                             | Expected                                    | Actual                                                                               | Status |
|-------|---------|-------------------------------------|---------------------------------------------|--------------------------------------------------------------------------------------|--------|
| CR-01 | Positif | Rekap respon per unit Sep-Des 2026  | 6 unit; 211: 6 penanganan, 3 melewati batas | Tanpa error; output memuat 211 \| patroli \| 6 \| 28.67 \| 43.00 \| 3; verifikasi: 6 | PASS   |
| CR-02 | Positif | Rekap periode tanpa data            | 0 baris tanpa error                         | Tanpa error; output memuat 0                                                         | PASS   |
| CR-03 | Positif | Cursor berparameter: ambang 200 jam | 0 baris                                     | Tanpa error; output memuat 0                                                         | PASS   |

#### Keamanan

| ID    | Jenis   | Langkah                                                      | Expected                               | Actual                                                                               | Status |
|-------|---------|--------------------------------------------------------------|----------------------------------------|--------------------------------------------------------------------------------------|--------|
| SC-01 | Positif | Petugas membaca laporan (RLS: hanya miliknya)                | 7 baris, 0 milik orang lain            | Tanpa error; output memuat 7 \| 0                                                    | PASS   |
| SC-02 | Negatif | Petugas membaca kolom password_hash                          | Ditolak (hak kolom) (42501)            | ERROR 42501: permission denied for table pengguna                                    | PASS   |
| SC-03 | Negatif | Petugas menghapus laporan                                    | Ditolak (42501)                        | ERROR 42501: permission denied for table laporan_kejadian                            | PASS   |
| SC-04 | Negatif | Petugas mengubah laporan milik petugas lain                  | 0 baris berubah (RLS)                  | Tanpa error; output memuat UPDATE 0; verifikasi: t                                   | PASS   |
| SC-05 | Negatif | Petugas mencatat approval                                    | Ditolak (42501)                        | ERROR 42501: permission denied for table approval                                    | PASS   |
| SC-06 | Positif | Petugas membuat laporan sendiri lewat function               | Berhasil                               | Tanpa error; verifikasi: 1                                                           | PASS   |
| SC-07 | Negatif | Petugas membuat laporan atas nama petugas lain               | Ditolak RLS (42501)                    | ERROR 42501: new row violates row-level security policy for table "laporan_kejadian" | PASS   |
| SC-08 | Positif | Supervisor menyetujui tahap 1                                | Status disetujui_supervisor            | Tanpa error; verifikasi: disetujui_supervisor                                        | PASS   |
| SC-09 | Negatif | Supervisor mengubah laporan                                  | Ditolak (42501)                        | ERROR 42501: permission denied for table laporan_kejadian                            | PASS   |
| SC-10 | Positif | Akun laporan membaca view agregat                            | n = 6                                  | Tanpa error; output memuat 6                                                         | PASS   |
| SC-11 | Negatif | Akun laporan membaca tabel laporan_kejadian                  | Ditolak (42501)                        | ERROR 42501: permission denied for table laporan_kejadian                            | PASS   |
| SC-12 | Negatif | Staff mencoba DROP TABLE                                     | Ditolak (bukan pemilik) (42501)        | ERROR 42501: must be owner of table approval; verifikasi: 66                         | PASS   |
| SC-13 | Negatif | Teks injeksi lewat parameter function                        | Disimpan sebagai teks, tabel tetap ada | Tanpa error; verifikasi: 66 \| x'); DROP TABLE tol.approval; --                      | PASS   |
| SC-14 | Negatif | Staff menghapus laporan selesai (punya hak, dilarang aturan) | Ditolak trigger (P0001)                | ERROR P0001: Hanya laporan berstatus baru (salah input) yang dapat dihapus           | PASS   |

#### Integritas

| ID    | Jenis   | Langkah                                              | Expected           | Actual                                                                                                          | Status |
|-------|---------|------------------------------------------------------|--------------------|-----------------------------------------------------------------------------------------------------------------|--------|
| IN-01 | Positif | Tidak ada penanganan yatim                           | yatim = 0          | Tanpa error; output memuat 0                                                                                    | PASS   |
| IN-02 | Positif | Status akhir = riwayat terakhir setelah alur lengkap | beda = 0           | Tanpa error; output memuat 0                                                                                    | PASS   |
| IN-03 | Negatif | Laporan dengan kategori tidak ada                    | Ditolak FK (23503) | ERROR 23503: insert or update on table "laporan_kejadian" violates foreign key constraint "fk_laporan_kategori" | PASS   |

#### Pemulihan

| ID    | Jenis   | Langkah                                              | Expected         | Actual                      | Status |
|-------|---------|------------------------------------------------------|------------------|-----------------------------|--------|
| RC-01 | Positif | DELETE salah di dalam transaksi lalu ROLLBACK        | 32 baris kembali | Tanpa error; verifikasi: 32 | PASS   |
| RC-02 | Positif | Pulihkan baris terhapus permanen dari tabel cadangan | 32 baris kembali | Tanpa error; verifikasi: 32 | PASS   |

Bukti tiap ID (SQL, output, verifikasi) ada di Lampiran D dengan ID yang sama.

## 23. Deployment, Reproduksi, dan Backup/Recovery

Pemasangan dari database kosong dilakukan dua kali, checksum md5 isi tiap tabel dibandingkan, dipasang ulang di atas database yang sudah berisi data tambahan, lalu backup `pg_dump` schema tol dipulihkan ke database lain dan dibandingkan. Pemulihan dasar juga diuji pada RC-01 (ROLLBACK) dan RC-02 (tabel cadangan). Log lengkap ada di bukti/out_deployment.txt pada paket.

| Langkah                                                          | Hasil                                                                       |
|------------------------------------------------------------------|-----------------------------------------------------------------------------|
| Pasang ke-1 dari database kosong (install.sql + 08_keamanan.sql) | Smoke test 12/12 LULUS                                                      |
| Pasang ke-2 dari database kosong                                 | Smoke test 12/12 LULUS; checksum 10 tabel identik dengan pasang ke-1        |
| Pasang ulang di atas database berisi data tambahan               | Smoke test 12/12 LULUS (data kembali ke kondisi awal)                       |
| pg_dump -n tol -Fc lalu pg_restore ke db_pulih                   | Backup 62.808 byte; checksum 10 tabel identik; smoke test di db_pulih LULUS |

#### Hasil smoke test (pasang ke-1)

```text
 dari database kosong (install.sql +
```

#### Checksum md5 per tabel (asli = hasil pemulihan)

```text
role 9eedfb520a2491c29228a2d7ea9fd26d
pengguna db606947ff92c71f06ac3235b2441138
kategori_kejadian 7a95ea00e92bb4e135f4b006f3b9028d
unit_petugas 23a7e8d760da00270bcb34f8b2ecc13e
laporan_kejadian 0be5b5d5514d5f377f7c3020dbd14c94
kendaraan_terlibat 3815099f2925eb2285510764a89671dc
foto_dokumentasi 9abe20e7607d4e7a1633f4fc1975ff1a
penanganan_laporan 569ff670ebe1644d4a87673a344cec2b
riwayat_status 660b59e3d30971a22d60330ba45372fe
approval baa2b922be13427686999f69026b4e98
```

#### Rencana backup dan recovery (proporsional dengan kasus)

| Aspek                            | Rencana                                                                                                                                                                               |
|----------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Kesalahan input sesaat           | Operasi berisiko dijalankan di dalam transaksi; ROLLBACK sebelum COMMIT (RC-01)                                                                                                       |
| Baris terhapus yang sudah COMMIT | Salin baris dari tabel cadangan atau dari backup terakhir (RC-02)                                                                                                                     |
| Backup rutin                     | Fasilitas backup bawaan proyek Supabase sesuai paket yang dipakai, ditambah backup mandiri `pg_dump -n tol -Fc` (atau `supabase db dump`) mingguan dan sebelum setiap perubahan skema |
| Penyimpanan                      | File backup disimpan di luar proyek Supabase (penyimpanan kelompok), tidak di repositori publik                                                                                       |
| Uji restore                      | Restore ke database/proyek lain lalu jalankan 09_smoke_test.sql dan bandingkan checksum, minimal sekali per bulan                                                                     |
| Target                           | Kehilangan data maksimal satu minggu untuk data uji; untuk produksi perlu backup harian/PITR (di luar cakupan)                                                                        |

## Lampiran D. Evidence Test Case

Bukti tiap test case per baris: ID, akun, SQL yang dijalankan, lalu (-\>) pesan error atau baris output kunci dari psql, hasil verifikasi, dan status. Expected result ada di bab 22. Log mentah lengkap ada di bukti/test_results.json.

#### Constraint

```text
CN-01 [postgres] INSERT INTO pengguna(id_role,nama_lengkap,username,password_hash) VALUES (1,'Uji Petugas','uji_ops',md5('x'));
   -> INSERT 0 1 | verifikasi: 11 | PASS
CN-02 [postgres] INSERT INTO pengguna(id_role,nama_lengkap,username,password_hash) VALUES (1,'Andi Lain','andi_ops',md5('x'));
   -> ERROR:  23505: duplicate key value violates unique constraint "uq_pengguna_username" | verifikasi: 10 | PASS
CN-03 [postgres] INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (1,3,'2026-12-17 07:00','16.5','A','uji');
   -> ERROR:  23514: new row for relation "laporan_kejadian" violates check constraint "ck_laporan_km" | PASS
CN-04 [postgres] INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (1,3,'2026-12-17 07:00','16+500','C','uji');
   -> ERROR:  23514: new row for relation "laporan_kejadian" violates check constraint "ck_laporan_jalur" | PASS
CN-05 [postgres] INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (1,3,'2026-12-17 07:00','16+500','A',NULL);
   -> ERROR:  23502: null value in column "uraian_kejadian" of relation "laporan_kejadian" violates not-null constraint | PASS
CN-06 [postgres] INSERT INTO kendaraan_terlibat(id_laporan,jenis_kendaraan,golongan) VALUES (38,'Truk','VI');
   -> ERROR:  23514: new row for relation "kendaraan_terlibat" violates check constraint "ck_kendaraan_golongan" | PASS
CN-07 [postgres] UPDATE laporan_kejadian SET waktu_selesai = waktu_tiba_tkp - INTERVAL '10 minutes' WHERE id_laporan = 38;
   -> ERROR:  23514: new row for relation "laporan_kejadian" violates check constraint "ck_laporan_selesai" | verifikasi: t | PASS
CN-08 [postgres] UPDATE laporan_kejadian SET respon_time_menit = 1 WHERE id_laporan = 1;
   -> ERROR:  428C9: column "respon_time_menit" can only be updated to DEFAULT | PASS
CN-09 [postgres] INSERT INTO penanganan_laporan(id_laporan,id_unit,peran_unit,nama_petugas_pelaksana) VALUES (39,1,'utama','Andi Saputra');
   -> ERROR:  23505: duplicate key value violates unique constraint "pk_penanganan" | verifikasi: 2 | PASS
CN-10 [postgres] INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (35,7,1,'ditolak');
   -> ERROR:  23514: new row for relation "approval" violates check constraint "ck_approval_catatan" | verifikasi: menunggu_approval | PASS
CN-11 [postgres] INSERT INTO pengguna(id_role,nama_lengkap,username,password_hash) VALUES (1,'Uji','Andi Baru',md5('x'));
   -> ERROR:  23514: new row for relation "pengguna" violates check constraint "ck_pengguna_username" | PASS
```

#### Relasi

```text
RL-01 [postgres] INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (999,3,'2026-12-17 07:00','16+500','A','uji');
   -> ERROR:  23503: insert or update on table "laporan_kejadian" violates foreign key constraint "fk_laporan_pelapor" | PASS
RL-02 [postgres] DELETE FROM pengguna WHERE id_pengguna = 1;
   -> ERROR:  23503: update or delete on table "pengguna" violates foreign key constraint "fk_laporan_pelapor" on table "laporan_kejadian" | verifikasi: 10 | PASS
RL-03 [postgres] DELETE FROM kategori_kejadian WHERE id_kategori = 1;
   -> ERROR:  23503: update or delete on table "kategori_kejadian" violates foreign key constraint "fk_laporan_kategori" on table "laporan_kejadian" | PASS
RL-04 [postgres] INSERT INTO kategori_kejadian(nama_kategori,sub_kendala) VALUES ('gangguan_lain','uji hapus'); DELETE FROM kategori_kejadian WHERE sub_kendala='uji hapus';
   -> DELETE 1 | verifikasi: 9 | PASS
RL-05 [postgres] DELETE FROM laporan_kejadian WHERE id_laporan = 40;
   -> DELETE 1 | verifikasi: 0 | 0 | PASS
RL-06 [postgres] DELETE FROM laporan_kejadian WHERE id_laporan = 1;
   -> ERROR:  P0001: Hanya laporan berstatus baru (salah input) yang dapat dihapus | verifikasi: 40 | PASS
```

#### DML

```text
DM-01 [postgres] SELECT fn_buat_laporan(1, 3::SMALLINT, '2026-12-17 07:00', '21+300', 'A', 'Ban pecah truk') AS id_baru;
   ->       41 | verifikasi: baru | 1 | PASS
DM-02 [postgres] UPDATE laporan_kejadian SET uraian_kejadian = 'Kehabisan BBM, menunggu derek' WHERE id_laporan = 38 RETURNING id_laporan, uraian_kejadian;
   -> UPDATE 1 | verifikasi: Kehabisan BBM, menunggu derek | PASS
DM-03 [postgres] UPDATE laporan_kejadian SET lokasi_km = '1+000' WHERE id_laporan = 1;
   -> ERROR:  P0001: Detail laporan terkunci setelah diajukan untuk approval | PASS
DM-04 [postgres] BEGIN; SELECT COUNT(*) AS akan_dihapus FROM laporan_kejadian WHERE status_laporan='baru'; DELETE FROM laporan_kejadian WHERE status_laporan='baru' RETURNING id_laporan; COMMIT;
   -> COMMIT | verifikasi: 39 | PASS
DM-05 [postgres] INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian,status_laporan) VALUES (1,3,'2026-12-17 07:00','16+500','A','uji','selesai');
   -> ERROR:  P0001: Laporan baru harus berstatus baru tanpa waktu tiba/selesai | PASS
```

#### DQL

```text
DQ-01 [postgres] SELECT string_agg(kode_unit, ',' ORDER BY kode_unit) AS unit FROM (SELECT u.kode_unit FROM penanganan_laporan pl JOIN unit_petugas u USING (id_unit) JOIN laporan_kejadian l USING (id_laporan) WHERE pl.peran_unit='utama' AND l.durasi_penanganan_menit IS NOT NULL GROUP BY u.kode_unit HAVING COUNT(*) >= 5) x;
   ->  211,212,G01,G03 | PASS
DQ-02 [postgres] SELECT (SELECT SUM(jumlah_laporan) FROM v_rekap_bulanan) AS dari_view, (SELECT COUNT(*) FROM laporan_kejadian WHERE status_laporan<>'ditolak') AS dari_tabel;
   ->         38 |         38 | verifikasi: 38 | 38 | PASS
DQ-03 [postgres] SELECT string_agg(kode_unit, ',' ORDER BY kode_unit) AS unit FROM unit_petugas u WHERE NOT EXISTS (SELECT 1 FROM penanganan_laporan p WHERE p.id_unit=u.id_unit);
   ->  A01,G04 | PASS
DQ-04 [postgres] SELECT COUNT(*) AS selisih FROM laporan_kejadian WHERE respon_time_menit IS DISTINCT FROM ROUND(EXTRACT(EPOCH FROM (waktu_tiba_tkp-waktu_lapor))/60.0,2);
   ->        0 | PASS
DQ-05 [postgres] SELECT respon_time FROM laporan_kejadian;
   -> ERROR:  42703: column "respon_time" does not exist | PASS
DQ-06 [postgres] SELECT COUNT(*) AS n FROM fn_laporan_tertunda('2026-12-17 08:00', 24);
   ->  4 | PASS
```

#### Transaksi

```text
TX-01 [postgres] BEGIN; UPDATE unit_petugas SET posisi_siaga_km='13+000' WHERE kode_unit='211'; COMMIT; ROLLBACK;
   -> LOCATION:  UserAbortTransactionBlock, xact.c:4131 | verifikasi: 13+000 | PASS
TX-02 [postgres] BEGIN; UPDATE unit_petugas SET posisi_siaga_km='13+000' WHERE kode_unit='211'; ROLLBACK;
   -> ROLLBACK | verifikasi: 12+000 | PASS
TX-03 [postgres] BEGIN; UPDATE unit_petugas SET posisi_siaga_km='13+000' WHERE kode_unit='211'; SAVEPOINT s1; UPDATE unit_petugas SET posisi_siaga_km='27+000' WHERE kode_unit='212'; ROLLBACK TO SAVEPOINT s1; COMMIT;
   -> COMMIT | verifikasi: 13+000,26+000 | PASS
TX-04 [postgres] BEGIN; ROLLBACK TO SAVEPOINT tidak_ada;
   -> ERROR:  3B001: savepoint "tidak_ada" does not exist | PASS
TX-05 [postgres] BEGIN; SELECT fn_buat_laporan(1, 4::SMALLINT, '2026-12-17 07:45', '30+100', 'B', 'uji gagal'); SELECT fn_tugaskan_unit(41, 'G04', 'utama', 'Petugas uji'); COMMIT;
   -> ERROR:  P0001: Unit sedang bertugas atau nonaktif | verifikasi: 40 | PASS
```

#### View

```text
VW-01 [postgres] UPDATE v_laporan_aktif SET uraian_kejadian='Mesin mati di bahu jalan' WHERE id_laporan=38;
   -> UPDATE 1 | verifikasi: Mesin mati di bahu jalan | PASS
VW-02 [postgres] UPDATE v_laporan_aktif SET status_laporan='menunggu_approval' WHERE id_laporan=38;
   -> ERROR:  44000: new row violates check option for view "v_laporan_aktif" | verifikasi: ditangani | PASS
VW-03 [postgres] UPDATE v_rekap_bulanan SET jumlah_laporan=0;
   -> ERROR:  55000: cannot update view "v_rekap_bulanan" | PASS
VW-04 [postgres] UPDATE v_detail_laporan SET pelapor='X' WHERE id_laporan=1;
   -> ERROR:  55000: cannot update view "v_detail_laporan" | PASS
VW-05 [postgres] CREATE VIEW v_x AS SELECT * FROM unit_petugas WITH READ ONLY;
   -> ERROR:  42601: syntax error at or near "READ" | PASS
VW-06 [postgres] CREATE VIEW v_tmp AS SELECT * FROM unit_petugas; DROP VIEW v_tmp;
   -> DROP VIEW | verifikasi: 0 | 8 | PASS
VW-07 [tol_laporan] UPDATE v_kinerja_unit_readonly SET jumlah_penanganan=0;
   -> ERROR:  55000: cannot update view "v_kinerja_unit_readonly" | PASS
VW-08 [postgres] INSERT INTO v_laporan_aktif(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (2,7,'2026-12-17 06:30','28+100','B','Ban bekas di lajur 2');
   -> INSERT 0 1 | verifikasi: baru | 1 | PASS
```

#### Trigger

```text
TR-01 [postgres] SELECT fn_tugaskan_unit(40,'212','utama','Bayu Pratama'); SELECT fn_ubah_status(40,'menuju_tkp',2); SELECT fn_ubah_status(40,'ditangani',2); SELECT fn_ubah_status(40,'menunggu_approval',2); INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (40,7,1,'disetujui'); INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (40,9,2,'disetujui');
   -> INSERT 0 1 | verifikasi: selesai | 6 | siaga | PASS
TR-02 [postgres] SELECT fn_ubah_status(38,'menunggu_approval',3,'Kendaraan sudah diderek');
   -> fn_ubah_status  | verifikasi: t | 3/Kendaraan sudah diderek | siaga | PASS
TR-03 [postgres] UPDATE laporan_kejadian SET status_laporan='selesai' WHERE id_laporan=39;
   -> ERROR:  P0001: Transisi status laporan tidak sah: menuju_tkp -> selesai | verifikasi: menuju_tkp | PASS
TR-04 [postgres] UPDATE laporan_kejadian SET status_laporan='disetujui_supervisor' WHERE id_laporan=35;
   -> ERROR:  P0001: Perubahan status approval harus melalui tabel approval | PASS
TR-05 [postgres] INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (35,9,2,'disetujui');
   -> ERROR:  P0001: Urutan approval tidak sah (status laporan: menunggu_approval) | verifikasi: 0 | PASS
TR-06 [postgres] INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (35,1,1,'disetujui');
   -> ERROR:  P0001: Penyetuju tidak memiliki role untuk approval tahap 1 | PASS
TR-07 [postgres] INSERT INTO penanganan_laporan(id_laporan,id_unit,peran_unit,nama_petugas_pelaksana) VALUES (40,8,'utama','Petugas uji');
   -> ERROR:  P0001: Unit sedang bertugas atau nonaktif | PASS
TR-08 [postgres] INSERT INTO penanganan_laporan(id_laporan,id_unit,peran_unit,nama_petugas_pelaksana) VALUES (40,7,'utama','Petugas uji');
   -> ERROR:  P0001: Jenis unit ambulans tidak sesuai untuk kategori gangguan_lain | PASS
TR-09 [postgres] UPDATE laporan_kejadian SET status_laporan='menuju_tkp' WHERE id_laporan=40;
   -> ERROR:  P0001: Belum ada unit utama yang ditugaskan | PASS
TR-10 [postgres] UPDATE riwayat_status SET catatan='diubah' WHERE id_riwayat=1;
   -> ERROR:  P0001: Tabel riwayat_status bersifat append-only | PASS
TR-11 [postgres] DELETE FROM approval WHERE id_approval=1;
   -> ERROR:  P0001: Tabel approval bersifat append-only | verifikasi: 66 | PASS
TR-12 [postgres] INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (10,3,'2026-12-17 07:00','16+500','A','uji');
   -> ERROR:  P0001: Pelapor tidak aktif atau tidak berhak membuat laporan | PASS
TR-13 [postgres] INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan,catatan) VALUES (35,7,1,'ditolak','Foto tidak terbaca');
   -> INSERT 0 1 | verifikasi: ditolak | 7/Foto tidak terbaca | PASS
TR-14 [postgres] INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (1,3,LOCALTIMESTAMP + INTERVAL '1 day','16+500','A','uji');
   -> ERROR:  P0001: Waktu lapor tidak boleh di masa depan | PASS
```

#### Exception

```text
EX-01 [postgres] SELECT fn_buat_laporan(999, 3::SMALLINT, '2026-12-17 07:00', '21+300', 'A', 'uji');
   -> ERROR:  23503: Pelapor atau kategori tidak terdaftar | verifikasi: 40 | PASS
EX-02 [postgres] SELECT fn_buat_laporan(1, 3::SMALLINT, '2026-12-17 07:00', 'KM21', 'A', 'uji');
   -> ERROR:  23514: Format lokasi KM atau jalur tidak valid | PASS
EX-03 [postgres] SELECT fn_tugaskan_unit(39, '211', 'utama', 'Andi Saputra') AS hasil;
   ->  GAGAL: unit 211 sudah tercatat pada laporan 39 | verifikasi: 2 | PASS
EX-04 [postgres] SELECT fn_tugaskan_unit(40, 'X99', 'utama', 'uji');
   -> ERROR:  P0002: Unit X99 tidak terdaftar | PASS
EX-05 [postgres] SELECT fn_ubah_status(999, 'menuju_tkp', 1);
   -> ERROR:  P0002: Laporan 999 tidak ditemukan | PASS
EX-06 [postgres] SELECT * FROM fn_rekap_respon_unit('2026-12-31','2026-09-01');
   -> ERROR:  22023: Periode tidak valid: 2026-12-31 sampai 2026-09-01 | PASS
```

#### Cursor

```text
CR-01 [postgres] SELECT * FROM fn_rekap_respon_unit('2026-09-01','2026-12-31');
   ->  R01       | rescue     |                 2 |             17.00 |             25.00 |              0 | verifikasi: 6 | PASS
CR-02 [postgres] SELECT COUNT(*) AS jumlah_baris FROM fn_rekap_respon_unit('2025-01-01','2025-12-31');
   ->             0 | PASS
CR-03 [postgres] SELECT COUNT(*) AS n FROM fn_laporan_tertunda('2026-12-17 08:00', 200);
   ->  0 | PASS
```

#### Keamanan

```text
SC-01 [andi_ops] SELECT COUNT(*) AS n, COUNT(*) FILTER (WHERE id_pengguna_pelapor <> 1) AS milik_orang_lain FROM laporan_kejadian;
   ->  7 |                0 | PASS
SC-02 [andi_ops] SELECT password_hash FROM pengguna;
   -> ERROR:  42501: permission denied for table pengguna | PASS
SC-03 [andi_ops] DELETE FROM laporan_kejadian WHERE id_laporan=39;
   -> ERROR:  42501: permission denied for table laporan_kejadian | PASS
SC-04 [andi_ops] UPDATE laporan_kejadian SET uraian_kejadian='diubah andi' WHERE id_laporan=34;
   -> UPDATE 0 | verifikasi: t | PASS
SC-05 [andi_ops] INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (37,7,1,'disetujui');
   -> ERROR:  42501: permission denied for table approval | PASS
SC-06 [andi_ops] SELECT fn_buat_laporan(1, 3::SMALLINT, '2026-12-17 07:00', '21+300', 'A', 'Ban pecah') AS id_baru;
   ->       41 | verifikasi: 1 | PASS
SC-07 [andi_ops] INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (2,3,'2026-12-17 07:00','16+500','A','uji');
   -> ERROR:  42501: new row violates row-level security policy for table "laporan_kejadian" | PASS
SC-08 [gita_spv] INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (37,7,1,'disetujui');
   -> INSERT 0 1 | verifikasi: disetujui_supervisor | PASS
SC-09 [gita_spv] UPDATE laporan_kejadian SET uraian_kejadian='x' WHERE id_laporan=37;
   -> ERROR:  42501: permission denied for table laporan_kejadian | PASS
SC-10 [tol_laporan] SELECT COUNT(*) AS n FROM v_kinerja_unit_readonly;
   ->  6 | PASS
SC-11 [tol_laporan] SELECT * FROM laporan_kejadian;
   -> ERROR:  42501: permission denied for table laporan_kejadian | PASS
SC-12 [eka_staff] DROP TABLE approval;
   -> ERROR:  42501: must be owner of table approval | verifikasi: 66 | PASS
SC-13 [eka_staff] SELECT fn_buat_laporan(1, 7::SMALLINT, '2026-12-17 07:00', '5+000', 'A', 'x''); DROP TABLE tol.approval; --') AS id_baru;
   ->       41 | verifikasi: 66 | x'); DROP TABLE tol.approval; -- | PASS
SC-14 [eka_staff] DELETE FROM laporan_kejadian WHERE id_laporan=1;
   -> ERROR:  P0001: Hanya laporan berstatus baru (salah input) yang dapat dihapus | PASS
```

#### Integritas

```text
IN-01 [postgres] SELECT COUNT(*) AS yatim FROM penanganan_laporan p LEFT JOIN laporan_kejadian l USING (id_laporan) WHERE l.id_laporan IS NULL;
   ->      0 | PASS
IN-02 [postgres] SELECT fn_tugaskan_unit(40,'212','utama','Bayu Pratama'); SELECT fn_ubah_status(40,'menuju_tkp',2); SELECT COUNT(*) AS beda FROM laporan_kejadian l WHERE l.status_laporan <> (SELECT status_baru FROM riwayat_status r WHERE r.id_laporan=l.id_laporan ORDER BY waktu_perubahan DESC, id_riwayat DESC LIMIT 1);
   ->     0 | PASS
IN-03 [postgres] UPDATE laporan_kejadian SET id_kategori=99 WHERE id_laporan=40;
   -> ERROR:  23503: insert or update on table "laporan_kejadian" violates foreign key constraint "fk_laporan_kategori" | PASS
```

#### Pemulihan

```text
RC-01 [postgres] BEGIN; DELETE FROM kendaraan_terlibat; SELECT COUNT(*) AS saat_terhapus FROM kendaraan_terlibat; ROLLBACK;
   -> ROLLBACK | verifikasi: 32 | PASS
RC-02 [postgres] CREATE TABLE bak_kendaraan AS SELECT * FROM kendaraan_terlibat; DELETE FROM kendaraan_terlibat WHERE id_laporan = 4; SELECT COUNT(*) AS setelah_hapus FROM kendaraan_terlibat; INSERT INTO kendaraan_terlibat OVERRIDING SYSTEM VALUE SELECT * FROM bak_kendaraan b WHERE b.id_laporan = 4; DROP TABLE bak_kendaraan;
   -> DROP TABLE | verifikasi: 32 | PASS
```
