# Dari Rekap Excel ke Basis Data: Merancang Sistem Laporan Operasional Jalan Tol dengan PostgreSQL

*Portofolio mata kuliah INF209 Basis Data — Fachrery Muhammad & Raditya Silvano*

Setiap hari, petugas di ruas jalan tol menangani kejadian: kendaraan mogok, kecelakaan, ban bekas tergeletak di lajur, sampai hewan yang melintas. Di banyak tempat, semua itu masih direkap di Excel. Satu baris untuk satu kejadian, satu kolom berisi “211, G02” untuk unit yang menangani, dan dua kolom angka respon time yang diketik manual.

Untuk proyek akhir mata kuliah Basis Data, kami mencoba menjawab satu pertanyaan: kalau rekap itu dipindah ke basis data relasional yang dirancang dengan benar, masalah apa saja yang bisa diselesaikan oleh DBMS itu sendiri? Artikel ini menceritakan prosesnya, dari analisis kebutuhan sampai 83 test case.

> Semua data pada proyek ini adalah data sintetis. Tidak ada data operasional atau data pribadi nyata.

---

## 1. Masalah bisnis

Rekap Excel punya lima masalah yang berulang:

1. **Unit penanganan tidak atomik.** Sel “211, G02” tidak bisa dihitung per unit, jadi pertanyaan sederhana seperti “berapa kali unit G02 bertugas bulan ini?” harus dijawab manual.
2. **Respon time dihitung tangan.** Selisih waktu lapor dan waktu tiba diketik ulang, sehingga mudah salah dan tidak konsisten antar periode.
3. **Tidak ada riwayat status.** Kapan unit berangkat, tiba, dan selesai tidak tercatat dengan stempel waktu.
4. **Approval tidak terlacak.** Tidak ada jejak siapa yang menyetujui laporan dan kapan.
5. **Data tersebar.** File terpisah per periode membuat rekap triwulan lambat.

Ada empat pengguna yang terdampak: petugas operasional (membuat laporan dari lapangan), staff officer (memeriksa dan mengedit), supervisor (approval tahap 1), dan manager (approval tahap akhir).

## 2. Perancangan basis data

### Dari kebutuhan ke entitas

Kami mulai dari 11 kebutuhan informasi, misalnya rata-rata respon time per bulan, unit yang paling sering bertugas, dan laporan yang tertahan di approval. Lalu kami menuliskan 14 aturan bisnis yang harus ditegakkan, dan setiap aturan dipetakan ke mekanisme di database (constraint, trigger, atau hak akses) serta ke test case yang membuktikannya. Matriks keterlacakan ini membuat setiap tabel punya alasan untuk ada.

Hasilnya adalah 10 tabel:

![ERD logikal sistem laporan operasional jalan tol](../erd/erd_logikal.png)

*ERD logikal (notasi crow’s foot). Tabel pusat adalah `laporan_kejadian`.*

Keputusan desain terpenting ada di relasi laporan dan unit. Satu kejadian bisa ditangani beberapa unit (patroli dan derek), dan satu unit menangani banyak kejadian. Relasi many-to-many ini dipecah oleh tabel asosiatif `penanganan_laporan` dengan primary key gabungan `(id_laporan, id_unit)`. Sel “211, G02” kini menjadi dua baris, sehingga rekap per unit cukup dengan `GROUP BY`.

### Normalisasi

Kami berangkat dari satu baris Excel lalu menormalkannya bertahap:

- **1NF:** grup berulang (unit, kendaraan, approval) dipisah menjadi baris sendiri; “Kendala” dipecah menjadi kategori dan sub kendala.
- **2NF:** pada kunci (no_laporan, kode_unit), data kejadian hanya bergantung pada no_laporan dan data unit hanya pada kode_unit. Keduanya dipisah menjadi `laporan_kejadian` dan `unit_petugas`.
- **3NF:** ketergantungan transitif seperti laporan → pelapor → role dipindah ke `pengguna` dan `role`.

Kami juga sengaja menyimpan beberapa kolom turunan, misalnya status terakhir laporan, karena sering dibaca. Redundansi ini dinyatakan terbuka dan dijaga konsistensinya oleh trigger serta diperiksa oleh smoke test.

## 3. Implementasi di PostgreSQL (Supabase)

Soal mengizinkan DBMS selain Oracle yang disetujui dosen, dan kami memakai PostgreSQL melalui Supabase. Semua objek ditaruh di schema `tol` agar pemasangan ulang tidak menyentuh tabel lain.

### Respon time yang tidak bisa salah

Daripada menghitung di aplikasi, kami membiarkan DBMS yang menghitung lewat *generated column*:

```sql
respon_time_menit NUMERIC(8,2) GENERATED ALWAYS AS
  (ROUND(EXTRACT(EPOCH FROM (waktu_tiba_tkp - waktu_lapor)) / 60.0, 2)) STORED,
CONSTRAINT ck_laporan_tiba CHECK (waktu_tiba_tkp IS NULL OR waktu_tiba_tkp >= waktu_lapor)
```

Kolom ini terisi otomatis ketika waktu tiba dicatat, dan menolak diisi manual. CHECK di bawahnya memastikan waktu tiba tidak lebih awal dari waktu lapor.

### Query bisnis dengan JOIN dan HAVING

Contoh pertanyaan: *unit mana yang menangani minimal lima kejadian sebagai unit utama, dan berapa rata-rata durasinya?*

```sql
SELECT u.kode_unit, u.jenis_unit, COUNT(*) AS jumlah_penanganan,
       ROUND(AVG(l.respon_time_menit),2) AS rata_respon,
       ROUND(AVG(l.durasi_penanganan_menit),2) AS rata_durasi
  FROM penanganan_laporan pl
  JOIN unit_petugas u     ON u.id_unit = pl.id_unit
  JOIN laporan_kejadian l ON l.id_laporan = pl.id_laporan
 WHERE pl.peran_unit = 'utama' AND l.durasi_penanganan_menit IS NOT NULL
 GROUP BY u.id_unit, u.kode_unit, u.jenis_unit
HAVING COUNT(*) >= 5
 ORDER BY jumlah_penanganan DESC;
```

Pada data uji, query ini mengembalikan empat unit, dengan patroli 212 paling sering bertugas (10 kali, rata-rata respon 19,6 menit). Di Excel, angka ini butuh menyaring sel teks satu per satu.

### VIEW untuk tiap stakeholder

Kami membuat empat view dengan tujuan berbeda:

| View | Untuk | Sifat |
|---|---|---|
| `v_laporan_aktif` | Staff officer | Updatable, `WITH CHECK OPTION` |
| `v_detail_laporan` | Dashboard monitoring | Join laporan, kategori, pelapor, unit |
| `v_rekap_bulanan` | Manager | Agregat per bulan dan kategori |
| `v_kinerja_unit_readonly` | Akun dashboard | Hanya-baca, tanpa data pribadi |

`WITH CHECK OPTION` pada view pertama menolak perubahan yang membuat baris “keluar” dari view, misalnya mengubah status laporan menjadi menunggu approval lewat view laporan aktif. PostgreSQL tidak punya `WITH READ ONLY` seperti Oracle, jadi padanannya adalah view yang memang tidak updatable ditambah hak `SELECT` saja.

### Transaksi: semua atau tidak sama sekali

Penugasan unit dan perubahan status harus terjadi bersamaan. Untuk membuktikan atomisitas, kami sengaja membuat transaksi yang gagal di tengah:

```sql
BEGIN;
SELECT fn_buat_laporan(1, 4::SMALLINT, '2026-12-17 07:45', '30+100', 'B', 'Mesin mati');
SELECT fn_tugaskan_unit(41, 'G04', 'utama', 'Petugas uji');  -- G04 nonaktif -> ERROR
ROLLBACK;
```

Langkah kedua ditolak karena unit G04 nonaktif, dan laporan yang sudah dibuat di langkah pertama ikut batal. Jumlah laporan sebelum dan sesudah tetap 40. Kami juga mendemokan `SAVEPOINT` untuk membatalkan hanya sebagian langkah.

### Trigger untuk alur status dan approval berjenjang

Alur laporan adalah `baru → menuju_tkp → ditangani → menunggu_approval → disetujui_supervisor → selesai` (atau `ditolak`). Aturan ini ditegakkan trigger, bukan aplikasi, sehingga berlaku untuk semua klien. Setiap perubahan status otomatis menambah satu baris di `riwayat_status`, lengkap dengan siapa yang mengubah. Approval hanya bisa dilakukan lewat tabel `approval`: tahap 1 harus oleh supervisor, tahap 2 harus oleh manager, dan tahap 2 ditolak bila tahap 1 belum ada.

Rekap respon time per unit, yang dulu dihitung manual, kini dihasilkan function dengan cursor eksplisit (`OPEN–FETCH–CLOSE`) yang juga menghitung berapa penanganan melewati batas waktu.

### Keamanan: least privilege dan Row Level Security

Setiap aktor punya role database sendiri. Petugas tidak bisa membaca kolom `password_hash` (hak per kolom), tidak bisa menghapus laporan, dan dengan Row Level Security hanya melihat laporan miliknya. Supervisor hanya boleh membaca laporan dan mencatat approval. Akun dashboard hanya bisa membaca dua view agregat.

## 4. Optimasi indeks

Untuk menguji indeks secara adil, kami membuat 200.000 laporan sintetis di schema terpisah, lalu membandingkan `EXPLAIN (ANALYZE, BUFFERS)` sebelum dan sesudah indeks:

| Query | Sebelum | Sesudah |
|---|---|---|
| Antrean approval (status + waktu) | Seq Scan, 25,2 ms | Index Scan, 1,6 ms |
| Rekap satu bulan per kategori | Seq Scan, 22,0 ms | Index Only Scan, 3,6 ms |
| Kinerja satu unit dalam sebulan | Hash Join dua Seq Scan, 52,2 ms | Bitmap Index Scan + Index Scan, 15,1 ms |

Hasil setiap query dibuktikan sama sebelum dan sesudah indeks dengan membandingkan sidik md5, karena indeks tidak boleh mengubah kebenaran hasil. Angka waktu berasal dari satu kali pengukuran dan akan berbeda di mesin lain; jumlah buffer yang dibaca lebih stabil sebagai pembanding.

## 5. Pengujian

Kami menulis 83 test case positif dan negatif yang mencakup constraint, relasi, DML, query, transaksi, view, trigger, exception, cursor, keamanan, integritas, dan pemulihan. Setiap test case dijalankan dari pemasangan bersih, dicatat SQLSTATE yang muncul, lalu diverifikasi isi datanya. Hasil akhirnya 83 dari 83 PASS.

Kami juga menguji *reproducibility*: database dipasang dua kali dari kosong, checksum isi setiap tabel dibandingkan dan identik. Backup `pg_dump` yang dipulihkan ke database lain juga menghasilkan checksum yang sama.

## 6. Kendala dan solusinya

Bagian paling berharga justru test yang gagal di percobaan pertama:

- **RLS memblokir petugas membuat laporannya sendiri.** Fungsi pemetaan akun dibuat `SECURITY DEFINER`, sehingga `current_user` di dalamnya berubah menjadi pemilik fungsi. Solusinya, fungsi diubah menjadi `SECURITY INVOKER`. Pelajarannya: test yang lulus belum tentu lulus karena alasan yang benar.
- **Function gagal saat dipanggil dari SQL Editor Supabase.** Tabel dipanggil tanpa nama schema, sedangkan SQL Editor memakai `search_path` public. Semua function kemudian dikunci dengan `SET search_path = tol, pg_temp`.
- **Pemasangan ulang skrip keamanan gagal di database kedua.** Role PostgreSQL berlaku untuk seluruh server, bukan per database, jadi skrip diubah agar membuat role hanya bila belum ada.

## 7. Manfaat sistem

- Rekap per unit, per ruas, dan per periode cukup dengan satu query, tidak perlu menyaring sel teks.
- Respon time dan durasi tidak bisa salah hitung karena dihitung oleh DBMS.
- Setiap perubahan status dan keputusan approval punya jejak waktu dan pelaku yang tidak bisa diubah.
- Laporan yang tertahan di approval bisa dideteksi otomatis.
- Akses data mengikuti peran, sehingga data pribadi pelapor tidak terbuka untuk semua pengguna.

## 8. Kesimpulan

Banyak masalah rekap manual ternyata bisa diselesaikan di lapisan database: struktur yang ternormalisasi, constraint, generated column, trigger, dan hak akses. Aplikasi di atasnya nanti cukup menjadi antarmuka, karena aturan bisnis sudah dijaga DBMS. Pengembangan berikutnya adalah antarmuka web, pemetaan akun ke autentikasi Supabase, dan uji konkurensi.

---

**Tim**
- Fachrery Muhammad — analisis kebutuhan, ERD dan normalisasi, PL/pgSQL (trigger, function, cursor, exception), optimasi indeks
- Raditya Silvano — DDL dan data uji, portofolio query, VIEW dan transaksi, test plan dan evidence

Mata kuliah INF209 Basis Data, Program Studi Informatika. Dosen pengampu: Riny Nurhajati, S.T., M.T.I.

**Repositori:** GANTI_DENGAN_URL_GITHUB

**Referensi**
- PostgreSQL 16 Documentation: Generated Columns, CREATE VIEW, Row Security Policies, Using EXPLAIN, PL/pgSQL. https://www.postgresql.org/docs/16/
- Supabase Docs: Row Level Security. https://supabase.com/docs/guides/database/postgres/row-level-security
- Laporan teknis dan dokumentasi D01–D10 kelompok (tautan repositori di atas).

*#PostgreSQL #Database #Supabase #SQL #DataEngineering*
