# D01 – Deskripsi Kasus, Kebutuhan, Stakeholder, dan Aturan Bisnis

## 1. Latar Belakang dan Problem Statement

Pada operasional jalan tol, kejadian seperti kecelakaan, kendaraan mogok, dan gangguan lain (benda di jalan, genangan, hewan melintas) ditangani unit patroli, derek, dan rescue. Saat ini pencatatan dilakukan di Excel (rekap REKAP RESPON TIME dan LAPORAN KR GANGGUAN). Kolom “Yang Menangani” berisi beberapa unit dalam satu sel (misalnya “211, G02”), respon time dan lama penanganan dihitung manual, perubahan status tidak memiliki stempel waktu, foto bukti tidak terikat ke laporan, dan tidak ada jejak siapa yang menyetujui laporan. Akibatnya rekap per unit, per ruas, dan per periode lambat serta rawan salah hitung.

**Tujuan:** menyediakan basis data terpusat yang (1) mencatat laporan kejadian, kendaraan terlibat, foto, dan unit yang menangani secara atomik; (2) menghitung respon time dan durasi penanganan otomatis; (3) mencatat setiap perubahan status; (4) menegakkan approval berjenjang supervisor → manager; (5) membatasi akses sesuai peran; dan (6) menyediakan rekap untuk pelaporan.

Semua data pada dokumen ini adalah data sintetis. Tidak ada data operasional atau data pribadi nyata yang dipakai.

## 2. Pengguna Sistem

| Aktor                                  | Aktivitas                                                                  | Akses basis data                                                                |
|----------------------------------------|----------------------------------------------------------------------------|---------------------------------------------------------------------------------|
| Petugas operasional                    | Membuat laporan, menugaskan unit, memperbarui status lapangan, unggah foto | role_tol_petugas (akun uji andi_ops, bayu_ops); hanya laporan miliknya (RLS)    |
| Staff Officer                          | Monitor, review, edit, hapus laporan salah input, ekspor rekap             | role_tol_staff (eka_staff)                                                      |
| Supervisor                             | Approval tahap 1                                                           | role_tol_supervisor (gita_spv); baca + INSERT approval                          |
| Manager                                | Approval tahap akhir, membaca rekap periodik                               | role_tol_manager (indra_mgr)                                                    |
| Pembaca dashboard (tambahan rancangan) | Melihat kinerja unit dan rekap bulanan                                     | role_tol_laporan (tol_laporan); hanya view agregat                              |
| Pengguna jalan (eksternal)             | Melapor kejadian lewat petugas/call center                                 | Tidak mengakses basis data; nama dan nomor ponsel dicatat di kendaraan_terlibat |

## 3. Proses Bisnis

| Tahap | Proses                                             | Perubahan data / status                                           |
|-------|----------------------------------------------------|-------------------------------------------------------------------|
| A     | Laporan masuk (pengguna jalan atau temuan patroli) | INSERT laporan_kejadian, status = baru; riwayat otomatis          |
| B     | Penugasan unit (satu utama, boleh ada pendukung)   | INSERT penanganan_laporan; unit = bertugas                        |
| C     | Unit berangkat                                     | status = menuju_tkp                                               |
| D     | Unit tiba dan menangani; foto tiba_tkp             | status = ditangani; waktu_tiba_tkp terisi → respon time terhitung |
| E     | Penanganan selesai; foto selesai; data kendaraan   | status = menunggu_approval; waktu_selesai terisi; unit = siaga    |
| F     | Approval tahap 1 oleh supervisor                   | INSERT approval tahap 1 → disetujui_supervisor atau ditolak       |
| G     | Approval tahap akhir oleh manager                  | INSERT approval tahap 2 → selesai atau ditolak                    |
| H     | Rekap periodik                                     | Query/view rekap bulanan, kinerja unit, laporan tertunda          |

Pengecualian: laporan salah input dihapus Staff Officer selama masih berstatus baru; kecelakaan beruntun melibatkan lebih dari satu kendaraan; satu kejadian dapat ditangani beberapa unit.

## 4. Kebutuhan Informasi

| ID    | Kebutuhan informasi                                                |
|-------|--------------------------------------------------------------------|
| KI-01 | Rata-rata respon time dan durasi penanganan per bulan dan kategori |
| KI-02 | Jumlah kejadian per jalur dan kategori per periode (triwulan)      |
| KI-03 | Unit yang paling sering menangani dan rata-rata durasinya          |
| KI-04 | Laporan yang tertahan di approval melebihi ambang waktu            |
| KI-05 | Segmen KM yang paling sering terjadi kejadian (hotspot)            |
| KI-06 | Distribusi golongan kendaraan yang terlibat per kategori           |
| KI-07 | Persentase penolakan per supervisor                                |
| KI-08 | Laporan dengan respon time di atas rata-rata kategorinya           |
| KI-09 | Unit yang belum pernah ditugaskan                                  |
| KI-10 | Lama rata-rata laporan berada di tiap status                       |
| KI-11 | Rekap respon time per unit dan jumlah yang melewati batas          |

## 5. Aturan Bisnis

| ID    | Aturan                                                                                                                                                         | Penegakan di database                                          | Sumber                                 |
|-------|----------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------|----------------------------------------|
| BR-01 | Setiap laporan punya tepat satu pelapor aktif (petugas/staff) dan satu kategori                                                                                | NOT NULL, FK, trg_laporan_bi                                   | Blueprint                              |
| BR-02 | Setiap pengguna punya tepat satu role; hak akses mengikuti matriks role                                                                                        | FK id_role, GRANT, RLS                                         | Blueprint                              |
| BR-03 | Satu laporan dapat ditangani banyak unit; unit yang sama tidak tercatat dua kali pada laporan yang sama                                                        | PK komposit (id_laporan, id_unit)                              | Pola “211, G02” Excel                  |
| BR-04 | Status mengikuti alur baru → menuju_tkp → ditangani → menunggu_approval → disetujui_supervisor → selesai, atau → ditolak; setiap perubahan tercatat di riwayat | CHECK status, trg_laporan_bu, trg_laporan_au                   | Blueprint                              |
| BR-05 | Approval berjenjang: tahap 1 supervisor, tahap 2 manager setelah tahap 1 disetujui; status approval hanya berubah lewat tabel approval                         | UNIQUE (id_laporan, tahap), trg_approval_bi/ai, trg_laporan_bu | Blueprint                              |
| BR-06 | Respon time = tiba − lapor; durasi = selesai − tiba; dihitung DBMS; waktu tidak boleh terbalik                                                                 | Generated column, CHECK ck_laporan_tiba/selesai                | Blueprint                              |
| BR-07 | Petugas hanya melihat dan mengubah laporan miliknya; hanya Staff Officer yang menghapus                                                                        | RLS, GRANT                                                     | Blueprint                              |
| BR-08 | Jalur A/B; golongan I–V; KM berformat NN+NNN; tahap foto tiba_tkp/proses/selesai                                                                               | CHECK                                                          | Format Excel                           |
| BR-09 | Unit utama harus sesuai kategori (kecelakaan: patroli/rescue; mogok: derek/patroli; gangguan: patroli/derek/rescue) dan berstatus siaga                        | trg_penanganan_bi                                              | Laporan DAA kelompok                   |
| BR-10 | Detail kejadian terkunci setelah laporan diajukan untuk approval                                                                                               | trg_laporan_bu                                                 | Tambahan                               |
| BR-11 | Hanya laporan berstatus baru (salah input) yang boleh dihapus                                                                                                  | trg_laporan_bd, ON DELETE CASCADE ke anak                      | Blueprint (usulan soft delete)         |
| BR-12 | Riwayat status dan approval bersifat append-only                                                                                                               | trg_append_only                                                | Blueprint                              |
| BR-13 | Penolakan wajib disertai catatan                                                                                                                               | CHECK ck_approval_catatan                                      | Tambahan                               |
| BR-14 | Batas respon time 30 menit untuk rekap                                                                                                                         | Parameter fn_rekap_respon_unit                                 | ASUMSI, perlu konfirmasi ketentuan SPM |

## 6. Ruang Lingkup dan Batasan Sistem

- **Dicakup:** basis data (10 tabel), data uji sintetis, query rekap, view untuk stakeholder, transaksi, indeks, PL/pgSQL, keamanan, pengujian, backup/recovery.
- **Tidak dicakup:** antarmuka web/ponsel, penyimpanan file foto (hanya URL), integrasi GPS/peta, notifikasi, data operasional nyata.
- Waktu disimpan sebagai TIMESTAMP(0) waktu setempat (WIB) tanpa zona waktu; aplikasi wajib mengirim waktu WIB.
- Pemetaan akun database ke baris pengguna memakai kesamaan nama (username = nama role login). Di aplikasi Supabase sebenarnya pemetaan lazimnya memakai `auth.uid()`; ini belum diterapkan karena tidak ada antarmuka.
- Selesainya perawatan unit nonaktif ditandai manual oleh staff (status_unit).
- Batas respon time 30 menit adalah asumsi (BR-14).
- Uji konkurensi dua sesi dan uji beban belum dilakukan; trigger memakai SELECT ... FOR UPDATE untuk mengurutkan penugasan unit dan approval bersamaan.

## 7. Spesifikasi Kebutuhan Data

| ID    | Entitas            | Data yang disimpan                                                                   | Perkiraan pertumbuhan (asumsi) |
|-------|--------------------|--------------------------------------------------------------------------------------|--------------------------------|
| KD-01 | role               | nama role, deskripsi hak akses                                                       | Tetap (4)                      |
| KD-02 | pengguna           | role, nama, username, hash password, ponsel, unit kerja, status aktif                | Puluhan                        |
| KD-03 | kategori_kejadian  | kategori dan sub kendala                                                             | Jarang berubah                 |
| KD-04 | unit_petugas       | kode, jenis, posisi siaga, status                                                    | Belasan                        |
| KD-05 | laporan_kejadian   | pelapor, kategori, waktu, lokasi, uraian, status, waktu tiba/selesai, respon, durasi | Puluhan per hari               |
| KD-06 | kendaraan_terlibat | jenis, nomor polisi, golongan, pelapor pengguna jalan                                | 0–3 per laporan                |
| KD-07 | foto_dokumentasi   | URL file, stempel waktu, tahap                                                       | 2–5 per laporan                |
| KD-08 | penanganan_laporan | laporan, unit, peran, petugas pelaksana                                              | 1–3 per laporan                |
| KD-09 | riwayat_status     | status lama/baru, waktu, pengubah, catatan                                           | 5–7 per laporan                |
| KD-10 | approval           | tahap, keputusan, catatan, waktu, penyetuju                                          | ≤ 2 per laporan                |

## 8. Matriks Keterlacakan

| Kebutuhan           | Entitas / tabel                                         | Query / objek / laporan             | Uji                                   |
|---------------------|---------------------------------------------------------|-------------------------------------|---------------------------------------|
| KI-01               | laporan_kejadian, kategori_kejadian                     | BQ01, v_rekap_bulanan               | DQ-02                                 |
| KI-02               | laporan_kejadian, kategori_kejadian                     | BQ02                                | Output query                          |
| KI-03               | penanganan_laporan, unit_petugas, laporan_kejadian      | BQ03, v_kinerja_unit_readonly       | DQ-01, SC-10                          |
| KI-04               | laporan_kejadian, riwayat_status                        | BQ04, fn_laporan_tertunda           | DQ-06, CR-03                          |
| KI-05               | laporan_kejadian                                        | BQ05                                | Output query                          |
| KI-06               | kendaraan_terlibat, laporan_kejadian, kategori_kejadian | BQ06                                | Output query                          |
| KI-07               | approval, pengguna                                      | BQ07                                | TR-13                                 |
| KI-08               | laporan_kejadian, kategori_kejadian                     | BQ08                                | DQ-04                                 |
| KI-09               | unit_petugas, penanganan_laporan                        | BQ09                                | DQ-03                                 |
| KI-10               | riwayat_status                                          | BQ10                                | IN-02                                 |
| KI-11               | unit_petugas, penanganan_laporan, laporan_kejadian      | fn_rekap_respon_unit (cursor)       | CR-01, CR-02, EX-06                   |
| BR-01, BR-08        | laporan_kejadian, kendaraan_terlibat, pengguna          | Constraint DDL, trg_laporan_bi      | CN-01..11, RL-01, TR-12               |
| BR-03, BR-09        | penanganan_laporan                                      | PK komposit, trg_penanganan_bi      | CN-09, TR-07, TR-08, EX-03            |
| BR-04, BR-06, BR-10 | laporan_kejadian, riwayat_status                        | trg_laporan_bu/au, generated column | TR-01..04, TR-09, DM-03, CN-07, CN-08 |
| BR-05, BR-13        | approval                                                | trg_approval_bi/ai, CHECK           | TR-05, TR-06, TR-13, CN-10, SC-08     |
| BR-02, BR-07        | semua tabel                                             | GRANT, RLS                          | SC-01..14                             |
| BR-11, BR-12        | laporan_kejadian, riwayat_status, approval              | trg_laporan_bd, trg_append_only     | RL-05, RL-06, TR-10, TR-11            |
