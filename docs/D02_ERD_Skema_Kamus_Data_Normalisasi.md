# D02 – ERD, Skema Relasional, Kamus Data, dan Normalisasi sampai 3NF

## 9. ERD Konseptual

<img src="../erd/erd_konseptual.png" class="fig" />

Gambar 1. ERD konseptual (notasi Chen). Relasi many-to-many LAPORAN_KEJADIAN–UNIT_PETUGAS diuraikan oleh entitas asosiatif PENANGANAN_LAPORAN. PENGGUNA berperan sebagai pelapor, pengunggah foto, pengubah status, dan penyetuju.

## 10. ERD Logikal

<img src="../erd/erd_logikal.png" class="fig" style="max-height:640px" />

Gambar 2. ERD logikal (crow’s foot) 10 tabel. GEN = generated column; UQ\* = bagian dari UNIQUE gabungan.

## 11. Kardinalitas, PK, dan FK

| Relasi                                | Kardinalitas | FK                                               | Keterangan                         |
|---------------------------------------|--------------|--------------------------------------------------|------------------------------------|
| role → pengguna                       | 1 : 0..N     | pengguna.id_role                                 | Wajib punya role                   |
| pengguna → laporan_kejadian           | 1 : 0..N     | laporan_kejadian.id_pengguna_pelapor             | Wajib                              |
| kategori_kejadian → laporan_kejadian  | 1 : 0..N     | laporan_kejadian.id_kategori                     | Wajib                              |
| laporan_kejadian → kendaraan_terlibat | 1 : 0..N     | kendaraan_terlibat.id_laporan                    | Gangguan lain bisa tanpa kendaraan |
| laporan_kejadian → foto_dokumentasi   | 1 : 0..N     | foto_dokumentasi.id_laporan                      |                                    |
| pengguna → foto_dokumentasi           | 1 : 0..N     | foto_dokumentasi.id_pengguna_pengunggah          |                                    |
| laporan_kejadian ↔ unit_petugas       | M : N        | penanganan_laporan (id_laporan, id_unit)         | Dipecah entitas asosiatif          |
| laporan_kejadian → riwayat_status     | 1 : 1..N     | riwayat_status.id_laporan                        | Minimal satu (status baru)         |
| pengguna → riwayat_status             | 1 : 0..N     | riwayat_status.id_pengguna_pengubah              |                                    |
| laporan_kejadian → approval           | 1 : 0..2     | approval.id_laporan + UNIQUE (id_laporan, tahap) | Maksimal satu per tahap            |
| pengguna → approval                   | 1 : 0..N     | approval.id_pengguna_penyetuju                   | Supervisor/manager                 |

Semua PK tunggal memakai surrogate key `GENERATED ALWAYS AS IDENTITY`; PK penanganan_laporan adalah komposit. FK ke data master dan approval memakai ON DELETE RESTRICT. FK dari kendaraan_terlibat, foto_dokumentasi, penanganan_laporan, dan riwayat_status ke laporan memakai ON DELETE CASCADE, tetapi trigger hanya mengizinkan penghapusan laporan berstatus baru, sehingga cascade hanya membersihkan laporan salah input.

## 12. Skema Relasional dan Constraint

role (<u>id_role</u>, nama_role, deskripsi_hak_akses)  
pengguna (<u>id_pengguna</u>, id_role\*, nama_lengkap, username, password_hash, no_hp, unit_kerja, status_aktif, created_at)  
kategori_kejadian (<u>id_kategori</u>, nama_kategori, sub_kendala)  
unit_petugas (<u>id_unit</u>, kode_unit, jenis_unit, posisi_siaga_km, status_unit)  
laporan_kejadian (<u>id_laporan</u>, id_pengguna_pelapor\*, id_kategori\*, waktu_lapor, lokasi_km, lokasi_jalur, uraian_kejadian, status_laporan, waktu_tiba_tkp, waktu_selesai, respon_time_menit, durasi_penanganan_menit, created_at)  
kendaraan_terlibat (<u>id_kendaraan_terlibat</u>, id_laporan\*, jenis_kendaraan, nomor_polisi, golongan, nama_pelapor, no_hp_pelapor)  
foto_dokumentasi (<u>id_foto</u>, id_laporan\*, id_pengguna_pengunggah\*, url_file, timestamp_foto, tahap_dokumentasi)  
penanganan_laporan (<u>id_laporan\*, id_unit\*</u>, peran_unit, nama_petugas_pelaksana, waktu_ditugaskan)  
riwayat_status (<u>id_riwayat</u>, id_laporan\*, status_lama, status_baru, waktu_perubahan, id_pengguna_pengubah\*, catatan)  
approval (<u>id_approval</u>, id_laporan\*, id_pengguna_penyetuju\*, tahap, keputusan, catatan, waktu_keputusan)

Garis bawah = PK, tanda \* = FK. Ringkasan 20 CHECK constraint yang terpasang (definisi lengkap di 01_ddl.sql, Lampiran A):

| Tabel              | CHECK                                     | Kondisi                                                                               |
|--------------------|-------------------------------------------|---------------------------------------------------------------------------------------|
| pengguna           | ck_pengguna_username                      | `username ~ '^[a-z0-9_]{3,50}$'`                                                      |
| pengguna           | ck_pengguna_hp                            | `no_hp NULL atau ~ '^08[0-9]{8,13}$'`                                                 |
| role               | ck_role_nama                              | `nama_role IN (4 role)`                                                               |
| kategori_kejadian  | ck_kategori_nama                          | `nama_kategori IN ('kecelakaan','kendaraan_mogok','gangguan_lain')`                   |
| unit_petugas       | ck_unit_jenis / ck_unit_status            | `jenis IN (patroli, derek, rescue, ambulans); status IN (siaga, bertugas, nonaktif)`  |
| unit_petugas       | ck_unit_km / ck_unit_kode                 | `posisi ~ '^[0-9]{1,3}\+[0-9]{3}$'; kode ~ '^[A-Z0-9]{2,10}$'`                        |
| laporan_kejadian   | ck_laporan_km / ck_laporan_jalur          | `lokasi_km berformat NN+NNN; lokasi_jalur IN ('A','B')`                               |
| laporan_kejadian   | ck_laporan_status                         | `status_laporan IN (7 status alur)`                                                   |
| laporan_kejadian   | ck_laporan_tiba                           | `waktu_tiba_tkp NULL atau >= waktu_lapor`                                             |
| laporan_kejadian   | ck_laporan_selesai                        | `waktu_selesai NULL atau (waktu_tiba_tkp terisi dan waktu_selesai >= waktu_tiba_tkp)` |
| kendaraan_terlibat | ck_kendaraan_golongan / ck_kendaraan_hp   | `golongan IN ('I'..'V'); no_hp_pelapor berformat 08…`                                 |
| foto_dokumentasi   | ck_foto_tahap                             | `tahap IN ('tiba_tkp','proses','selesai')`                                            |
| penanganan_laporan | ck_penanganan_peran                       | `peran_unit IN ('utama','pendukung')`                                                 |
| approval           | ck_approval_tahap / ck_approval_keputusan | `tahap IN (1,2); keputusan IN ('disetujui','ditolak')`                                |
| approval           | ck_approval_catatan                       | `keputusan = 'disetujui' OR catatan IS NOT NULL`                                      |

## 13. Data Dictionary

#### role

| Kolom               | Tipe         | Null | Kunci | Default  | Keterangan          |
|---------------------|--------------|------|-------|----------|---------------------|
| id_role             | smallint     | NO   | PK    | identity | Identitas role      |
| nama_role           | varchar(30)  | NO   | UQ    |          | Nama role (4 aktor) |
| deskripsi_hak_akses | varchar(255) | NO   |       |          | Ringkasan hak akses |

#### pengguna

| Kolom         | Tipe         | Null | Kunci   | Default        | Keterangan                              |
|---------------|--------------|------|---------|----------------|-----------------------------------------|
| id_pengguna   | integer      | NO   | PK      | identity       | Identitas pengguna                      |
| id_role       | smallint     | NO   | FK→role |                | Role pengguna                           |
| nama_lengkap  | varchar(100) | NO   |         |                | Nama pengguna                           |
| username      | varchar(50)  | NO   | UQ      |                | Nama login; juga nama akun DB untuk RLS |
| password_hash | varchar(255) | NO   |         |                | Hash kata sandi                         |
| no_hp         | varchar(15)  | YES  |         |                | Nomor ponsel (sintetis)                 |
| unit_kerja    | varchar(50)  | YES  |         |                | Unit/bagian kerja                       |
| status_aktif  | boolean      | NO   |         | true           | Akun aktif atau tidak                   |
| created_at    | timestamp(0) | NO   |         | localtimestamp | Waktu baris dibuat                      |

#### kategori_kejadian

| Kolom         | Tipe        | Null | Kunci | Default  | Keterangan                              |
|---------------|-------------|------|-------|----------|-----------------------------------------|
| id_kategori   | smallint    | NO   | PK    | identity | Identitas kategori                      |
| nama_kategori | varchar(20) | NO   | UQ    |          | Kecelakaan/mogok/gangguan               |
| sub_kendala   | varchar(50) | NO   | UQ    |          | Rincian kendala (kolom "Kendala" Excel) |

#### unit_petugas

| Kolom           | Tipe        | Null | Kunci | Default  | Keterangan                    |
|-----------------|-------------|------|-------|----------|-------------------------------|
| id_unit         | smallint    | NO   | PK    | identity | Identitas unit                |
| kode_unit       | varchar(10) | NO   | UQ    |          | Kode unit (211, G01, ...)     |
| jenis_unit      | varchar(10) | NO   |       |          | Patroli/derek/rescue/ambulans |
| posisi_siaga_km | varchar(7)  | NO   |       |          | Posisi siaga (format NN+NNN)  |
| status_unit     | varchar(10) | NO   |       | 'siaga'  | Siaga/bertugas/nonaktif       |

#### laporan_kejadian

| Kolom                   | Tipe         | Null | Kunci                | Default        | Keterangan                    |
|-------------------------|--------------|------|----------------------|----------------|-------------------------------|
| id_laporan              | integer      | NO   | PK                   | identity       | Identitas laporan             |
| id_pengguna_pelapor     | integer      | NO   | FK→pengguna          |                | Petugas yang melapor          |
| id_kategori             | smallint     | NO   | FK→kategori_kejadian |                | Kategori kejadian             |
| waktu_lapor             | timestamp(0) | NO   |                      |                | Waktu laporan masuk           |
| lokasi_km               | varchar(7)   | NO   |                      |                | Lokasi KM (format 16+500)     |
| lokasi_jalur            | char(1)      | NO   |                      |                | Jalur A atau B                |
| uraian_kejadian         | text         | NO   |                      |                | Uraian singkat                |
| status_laporan          | varchar(25)  | NO   |                      | 'baru'         | Status alur laporan           |
| waktu_tiba_tkp          | timestamp(0) | YES  |                      |                | Waktu unit tiba di TKP        |
| waktu_selesai           | timestamp(0) | YES  |                      |                | Waktu penanganan selesai      |
| respon_time_menit       | numeric(8,2) | YES  |                      | generated      | Dihitung DBMS: tiba − lapor   |
| durasi_penanganan_menit | numeric(8,2) | YES  |                      | generated      | Dihitung DBMS: selesai − tiba |
| created_at              | timestamp(0) | NO   |                      | localtimestamp | Waktu baris dibuat            |

#### kendaraan_terlibat

| Kolom                 | Tipe         | Null | Kunci               | Default  | Keterangan                      |
|-----------------------|--------------|------|---------------------|----------|---------------------------------|
| id_kendaraan_terlibat | integer      | NO   | PK                  | identity | Identitas baris                 |
| id_laporan            | integer      | NO   | FK→laporan_kejadian |          | Laporan terkait                 |
| jenis_kendaraan       | varchar(30)  | NO   |                     |          | Merek/jenis kendaraan           |
| nomor_polisi          | varchar(12)  | YES  |                     |          | Nomor polisi (sintetis)         |
| golongan              | varchar(3)   | NO   |                     |          | Golongan tol I–V                |
| nama_pelapor          | varchar(100) | YES  |                     |          | Pengguna jalan yang melapor     |
| no_hp_pelapor         | varchar(15)  | YES  |                     |          | Nomor ponsel pelapor (sintetis) |

#### foto_dokumentasi

| Kolom                  | Tipe         | Null | Kunci               | Default  | Keterangan              |
|------------------------|--------------|------|---------------------|----------|-------------------------|
| id_foto                | integer      | NO   | PK                  | identity | Identitas foto          |
| id_laporan             | integer      | NO   | FK→laporan_kejadian |          | Laporan terkait         |
| id_pengguna_pengunggah | integer      | NO   | FK→pengguna         |          | Pengunggah              |
| url_file               | varchar(255) | NO   | UQ                  |          | Lokasi file di storage  |
| timestamp_foto         | timestamp(0) | NO   |                     |          | Stempel waktu foto      |
| tahap_dokumentasi      | varchar(10)  | NO   |                     |          | tiba_tkp/proses/selesai |

#### penanganan_laporan

| Kolom                  | Tipe         | Null | Kunci                   | Default        | Keterangan             |
|------------------------|--------------|------|-------------------------|----------------|------------------------|
| id_laporan             | integer      | NO   | FK→laporan_kejadian, PK |                | Laporan yang ditangani |
| id_unit                | smallint     | NO   | FK→unit_petugas, PK     |                | Unit yang menangani    |
| peran_unit             | varchar(10)  | NO   |                         | 'utama'        | Utama atau pendukung   |
| nama_petugas_pelaksana | varchar(100) | NO   |                         |                | Petugas di unit        |
| waktu_ditugaskan       | timestamp(0) | NO   |                         | localtimestamp | Waktu penugasan        |

#### riwayat_status

| Kolom                | Tipe         | Null | Kunci               | Default        | Keterangan             |
|----------------------|--------------|------|---------------------|----------------|------------------------|
| id_riwayat           | integer      | NO   | PK                  | identity       | Identitas riwayat      |
| id_laporan           | integer      | NO   | FK→laporan_kejadian |                | Laporan terkait        |
| status_lama          | varchar(25)  | YES  |                     |                | Status sebelum         |
| status_baru          | varchar(25)  | NO   |                     |                | Status sesudah         |
| waktu_perubahan      | timestamp(0) | NO   |                     | localtimestamp | Waktu perubahan        |
| id_pengguna_pengubah | integer      | NO   | FK→pengguna         |                | Pengguna yang mengubah |
| catatan              | varchar(255) | YES  |                     |                | Catatan perubahan      |

#### approval

| Kolom                 | Tipe         | Null | Kunci                   | Default        | Keterangan                      |
|-----------------------|--------------|------|-------------------------|----------------|---------------------------------|
| id_approval           | integer      | NO   | PK                      | identity       | Identitas approval              |
| id_laporan            | integer      | NO   | FK→laporan_kejadian, UQ |                | Laporan yang diputuskan         |
| id_pengguna_penyetuju | integer      | NO   | FK→pengguna             |                | Supervisor/manager              |
| tahap                 | smallint     | NO   | UQ                      |                | 1 = supervisor, 2 = manager     |
| keputusan             | varchar(10)  | NO   |                         |                | Disetujui/ditolak               |
| catatan               | varchar(255) | YES  |                         |                | Wajib bila ditolak              |
| waktu_keputusan       | timestamp(0) | NO   |                         | localtimestamp | Waktu keputusan (diisi trigger) |

## 14. Normalisasi 1NF–3NF

#### Bentuk tidak normal (UNF): satu baris rekap Excel

| No  | Tanggal/Jam      | Kendala           | Yang Menangani | KM     | Jalur | Golongan | Pelapor / HP                      | Respon | Lama | Disetujui               |
|-----|------------------|-------------------|----------------|--------|-------|----------|-----------------------------------|--------|------|-------------------------|
| 12  | 16-09-2026 08:10 | Mogok – ban pecah | 211, G02       | 16+500 | A     | I, II    | Ahmad F. / 0813…; Lina M. / 0813… | 14     | 35   | Gita (spv), Indra (mgr) |
| 13  | 16-09-2026 09:02 | Mogok – ban pecah | G02            | 22+100 | B     | I        | Rina S. / 0813…                   | 21     | 40   | Hadi (spv)              |

**Anomali pada bentuk ini.** *Update*: mengganti jenis unit G02 harus mengubah setiap sel yang memuat “G02”, dan sel “211, G02” mudah terlewat. *Insert*: unit baru (misalnya G03) tidak dapat dicatat sebelum pernah menangani kejadian. *Delete*: menghapus satu-satunya baris yang memuat R01 menghilangkan informasi bahwa R01 adalah unit rescue. Respon dan lama diketik manual sehingga bisa tidak cocok dengan jam kejadian. Rekap per unit tidak dapat dihitung karena “211, G02” bukan nilai atomik.

#### 1NF: nilai atomik, tanpa grup berulang

Grup berulang {unit}, {kendaraan/pelapor}, dan {approval} dipisah menjadi baris sendiri. “Kendala” dipecah menjadi kategori dan sub kendala; “Tanggal/Jam” menjadi satu nilai waktu.

| no_laporan | kode_unit | jenis_unit | peran     | kategori        | sub_kendala | waktu_lapor      | lokasi_km | pelapor_petugas | role_pelapor        |
|------------|-----------|------------|-----------|-----------------|-------------|------------------|-----------|-----------------|---------------------|
| 12         | 211       | patroli    | pendukung | kendaraan_mogok | ban pecah   | 2026-09-16 08:10 | 16+500    | Andi            | petugas_operasional |
| 12         | G02       | derek      | utama     | kendaraan_mogok | ban pecah   | 2026-09-16 08:10 | 16+500    | Andi            | petugas_operasional |
| 13         | G02       | derek      | utama     | kendaraan_mogok | ban pecah   | 2026-09-16 09:02 | 22+100    | Citra           | petugas_operasional |

Kunci relasi ini adalah gabungan (no_laporan, kode_unit). Data kendaraan dan approval dipindah ke relasi KENDARAAN(no_laporan, urutan, …) dan APPROVAL(no_laporan, tahap, …).

#### 2NF: tanpa ketergantungan parsial

Pada kunci (no_laporan, kode_unit): `no_laporan → kategori, sub_kendala, waktu_lapor, lokasi_km, lokasi_jalur, pelapor` dan `kode_unit → jenis_unit, posisi_siaga` hanya bergantung pada sebagian kunci. Keduanya dipisah menjadi LAPORAN_KEJADIAN dan UNIT_PETUGAS. Yang tersisa pada kunci gabungan hanya atribut yang bergantung pada kunci penuh: `(no_laporan, kode_unit) → peran_unit, nama_petugas_pelaksana, waktu_ditugaskan`, yaitu PENANGANAN_LAPORAN.

| Relasi hasil 2NF                                                                                                        | Contoh isi                                                                                           |
|-------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------|
| LAPORAN_KEJADIAN(<u>no_laporan</u>, kategori, sub_kendala, waktu_lapor, lokasi_km, lokasi_jalur, pelapor, role_pelapor) | 12 \| kendaraan_mogok \| ban pecah \| 2026-09-16 08:10 \| 16+500 \| A \| Andi \| petugas_operasional |
| UNIT_PETUGAS(<u>kode_unit</u>, jenis_unit, posisi_siaga_km)                                                             | G02 \| derek \| 20+000                                                                               |
| PENANGANAN_LAPORAN(<u>no_laporan, kode_unit</u>, peran_unit)                                                            | 12 \| G02 \| utama; 12 \| 211 \| pendukung                                                           |

#### 3NF: tanpa ketergantungan transitif

| Ketergantungan transitif                                     | Tindakan                                      | Anomali yang diatasi                         |
|--------------------------------------------------------------|-----------------------------------------------|----------------------------------------------|
| no_laporan → pelapor → role_pelapor, no_hp, unit_kerja       | Tabel PENGGUNA dan ROLE                       | Ganti role/ponsel cukup di satu baris        |
| no_laporan → sub_kendala → kategori                          | Tabel KATEGORI_KEJADIAN (UNIQUE kategori+sub) | Nama kategori tidak ditulis berbeda-beda     |
| no_laporan → penyetuju → role                                | APPROVAL.id_pengguna_penyetuju → PENGGUNA     | Role penyetuju diverifikasi dari satu sumber |
| no_laporan → status_terakhir; histori status di sel terpisah | Tabel RIWAYAT_STATUS                          | Histori tidak tertimpa                       |

#### Pengecualian yang disengaja (denormalisasi terkendali)

| Kolom turunan                                               | Alasan disimpan                                                                   | Pengendali                                                                  |
|-------------------------------------------------------------|-----------------------------------------------------------------------------------|-----------------------------------------------------------------------------|
| laporan_kejadian.respon_time_menit, durasi_penanganan_menit | Dipakai hampir semua rekap; dihitung DBMS sehingga tidak dapat salah              | Generated column; uji CN-08, DQ-04                                          |
| laporan_kejadian.status_laporan                             | Status terakhir juga dapat dibaca dari riwayat, tetapi disimpan untuk query cepat | Trigger mencatat riwayat; smoke test “status akhir beda dengan riwayat” = 0 |
| unit_petugas.status_unit                                    | Sebagian dapat disimpulkan dari penanganan aktif, tetapi status nonaktif tidak    | trg_penanganan_ai dan trg_laporan_au; smoke test = 0                        |

Dengan pengecualian tersebut, skema berada pada 3NF untuk atribut dasar; redundansi turunan dinyatakan terbuka dan dijaga konsistensinya oleh DBMS.
