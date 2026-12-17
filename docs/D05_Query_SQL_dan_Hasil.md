# D05 – Query SQL (JOIN, Agregasi, Filter) dan Hasil Eksekusi

## 17. Business Questions, Query, dan Hasil

Output berikut adalah hasil eksekusi nyata `05_query_portofolio.sql` pada data uji hasil install.sql.

#### BQ01 Berapa rata-rata respon time dan durasi penanganan per bulan dan kategori? (JOIN + GROUP BY)

```sql
SELECT to_char(l.waktu_lapor,'YYYY-MM') AS bulan, k.nama_kategori, COUNT(*) AS jumlah,
       ROUND(AVG(l.respon_time_menit),2) AS rata_respon, ROUND(AVG(l.durasi_penanganan_menit),2) AS rata_durasi
  FROM laporan_kejadian l JOIN kategori_kejadian k USING (id_kategori)
 WHERE l.status_laporan = 'selesai'
 GROUP BY 1, 2 ORDER BY 1, 2;
```

```text
bulan  |  nama_kategori  | jumlah | rata_respon | rata_durasi 
---------+-----------------+--------+-------------+-------------
 2026-09 | gangguan_lain   |      2 |       37.50 |       66.50
 2026-09 | kecelakaan      |      2 |       18.00 |       29.00
 2026-09 | kendaraan_mogok |      6 |       19.17 |       55.33
 2026-10 | gangguan_lain   |      1 |       43.00 |       81.00
 2026-10 | kecelakaan      |      3 |       16.00 |       30.00
 2026-10 | kendaraan_mogok |      5 |       25.60 |       43.20
 2026-11 | gangguan_lain   |      2 |       34.00 |       77.50
 2026-11 | kecelakaan      |      3 |       15.67 |       43.00
 2026-11 | kendaraan_mogok |      5 |       22.20 |       54.60
 2026-12 | gangguan_lain   |      1 |        8.00 |       22.00
 2026-12 | kendaraan_mogok |      1 |       39.00 |       41.00
(11 rows)
```

#### BQ02 Berapa jumlah kejadian per jalur dan kategori pada triwulan IV 2026? (filter + GROUP BY)

```sql
SELECT l.lokasi_jalur, k.nama_kategori, COUNT(*) AS jumlah
  FROM laporan_kejadian l JOIN kategori_kejadian k USING (id_kategori)
 WHERE l.waktu_lapor >= '2026-10-01' AND l.waktu_lapor < '2027-01-01'
 GROUP BY l.lokasi_jalur, k.nama_kategori ORDER BY l.lokasi_jalur, jumlah DESC;
```

```text
lokasi_jalur |  nama_kategori  | jumlah 
--------------+-----------------+--------
 A            | kecelakaan      |      7
 A            | kendaraan_mogok |      5
 A            | gangguan_lain   |      2
 B            | kendaraan_mogok |      9
 B            | gangguan_lain   |      5
 B            | kecelakaan      |      2
(6 rows)
```

#### BQ03 Unit mana yang menangani minimal 5 kejadian sebagai unit utama, dan berapa rata-rata durasinya?

```sql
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
```

```text
kode_unit | jenis_unit | jumlah_penanganan | rata_respon | rata_durasi 
-----------+------------+-------------------+-------------+-------------
 212       | patroli    |                10 |       19.60 |       40.90
 G01       | derek      |                 8 |       28.50 |       48.88
 G03       | derek      |                 7 |       14.86 |       58.14
 211       | patroli    |                 6 |       28.67 |       64.33
(4 rows)
```

#### BQ04 Laporan mana yang tertahan di approval lebih dari 24 jam per 17 Desember 2026 08:00?

```sql
SELECT d.id_laporan, d.status_laporan, d.menunggu_sejak, d.lama_jam, v.pelapor, v.unit_penanganan
  FROM fn_laporan_tertunda('2026-12-17 08:00', 24) d
  JOIN v_detail_laporan v USING (id_laporan)
 ORDER BY d.lama_jam DESC;
```

```text
id_laporan |    status_laporan    |   menunggu_sejak    | lama_jam |    pelapor    | unit_penanganan 
------------+----------------------+---------------------+----------+---------------+-----------------
         34 | disetujui_supervisor | 2026-12-10 15:58:00 |    160.0 | Bayu Pratama  | 212, G02
         35 | menunggu_approval    | 2026-12-11 16:40:00 |    135.3 | Citra Lestari | G03, 212
         36 | disetujui_supervisor | 2026-12-12 13:47:00 |    114.2 | Citra Lestari | G03
         37 | menunggu_approval    | 2026-12-13 09:20:00 |     94.7 | Andi Saputra  | 211
(4 rows)
```

#### BQ05 Segmen KM (per 5 km) mana yang paling sering terjadi kejadian? (GROUP BY + HAVING)

```sql
SELECT (split_part(lokasi_km,'+',1)::INT / 5) * 5 AS km_awal,
       (split_part(lokasi_km,'+',1)::INT / 5) * 5 + 5 AS km_akhir,
       COUNT(*) AS jumlah,
       string_agg(DISTINCT lokasi_jalur, '/') AS jalur
  FROM laporan_kejadian
 GROUP BY 1, 2
HAVING COUNT(*) >= 4
 ORDER BY jumlah DESC, km_awal;
```

```text
km_awal | km_akhir | jumlah | jalur 
---------+----------+--------+-------
      35 |       40 |      9 | A/B
      15 |       20 |      7 | A/B
       0 |        5 |      6 | A/B
      10 |       15 |      5 | A/B
      25 |       30 |      5 | A/B
      30 |       35 |      5 | A/B
(6 rows)
```

#### BQ06 Bagaimana distribusi golongan kendaraan yang terlibat per kategori? (JOIN + GROUP BY)

```sql
SELECT k.nama_kategori, kt.golongan, COUNT(*) AS jumlah_kendaraan
  FROM kendaraan_terlibat kt
  JOIN laporan_kejadian l ON l.id_laporan = kt.id_laporan
  JOIN kategori_kejadian k ON k.id_kategori = l.id_kategori
 GROUP BY k.nama_kategori, kt.golongan ORDER BY k.nama_kategori, kt.golongan;
```

```text
nama_kategori  | golongan | jumlah_kendaraan 
-----------------+----------+------------------
 kecelakaan      | I        |                8
 kecelakaan      | II       |                1
 kecelakaan      | III      |                1
 kecelakaan      | IV       |                1
 kecelakaan      | V        |                1
 kendaraan_mogok | I        |               16
 kendaraan_mogok | III      |                1
 kendaraan_mogok | IV       |                1
 kendaraan_mogok | V        |                2
(9 rows)
```

#### BQ07 Berapa persen keputusan tahap 1 yang ditolak oleh tiap supervisor? (agregasi bersyarat)

```sql
SELECT p.nama_lengkap AS supervisor, COUNT(*) AS jumlah_keputusan,
       COUNT(*) FILTER (WHERE a.keputusan = 'ditolak') AS ditolak,
       ROUND(100.0 * COUNT(*) FILTER (WHERE a.keputusan = 'ditolak') / COUNT(*), 1) AS persen_ditolak
  FROM approval a JOIN pengguna p ON p.id_pengguna = a.id_pengguna_penyetuju
 WHERE a.tahap = 1
 GROUP BY p.id_pengguna, p.nama_lengkap ORDER BY p.nama_lengkap;
```

```text
supervisor  | jumlah_keputusan | ditolak | persen_ditolak 
--------------+------------------+---------+----------------
 Gita Permata |               18 |       1 |            5.6
 Hadi Santoso |               17 |       1 |            5.9
(2 rows)
```

#### BQ08 Laporan mana yang respon time-nya di atas rata-rata kategorinya? (correlated subquery)

```sql
SELECT l.id_laporan, k.nama_kategori, l.lokasi_km, l.respon_time_menit,
       (SELECT ROUND(AVG(l2.respon_time_menit),2) FROM laporan_kejadian l2
         WHERE l2.id_kategori IN (SELECT id_kategori FROM kategori_kejadian
                                   WHERE nama_kategori = k.nama_kategori)) AS rata_kategori
  FROM laporan_kejadian l JOIN kategori_kejadian k USING (id_kategori)
 WHERE l.respon_time_menit > (SELECT AVG(l2.respon_time_menit) FROM laporan_kejadian l2
                               JOIN kategori_kejadian k2 USING (id_kategori)
                              WHERE k2.nama_kategori = k.nama_kategori)
 ORDER BY k.nama_kategori, l.respon_time_menit DESC;
```

```text
id_laporan |  nama_kategori  | lokasi_km | respon_time_menit | rata_kategori 
------------+-----------------+-----------+-------------------+---------------
         12 | gangguan_lain   | 2+400     |             43.00 |         30.88
         25 | gangguan_lain   | 26+300    |             43.00 |         30.88
          5 | gangguan_lain   | 38+800    |             38.00 |         30.88
          3 | gangguan_lain   | 25+100    |             37.00 |         30.88
         19 | gangguan_lain   | 3+600     |             37.00 |         30.88
         18 | kecelakaan      | 33+400    |             25.00 |         15.50
         30 | kecelakaan      | 33+200    |             23.00 |         15.50
          4 | kecelakaan      | 18+100    |             19.00 |         15.50
         10 | kecelakaan      | 16+000    |             17.00 |         15.50
         15 | kecelakaan      | 13+400    |             17.00 |         15.50
         23 | kendaraan_mogok | 4+200     |             42.00 |         21.90
          8 | kendaraan_mogok | 2+300     |             41.00 |         21.90
         33 | kendaraan_mogok | 25+300    |             39.00 |         21.90
         17 | kendaraan_mogok | 35+900    |             36.00 |         21.90
         11 | kendaraan_mogok | 26+700    |             32.00 |         21.90
         14 | kendaraan_mogok | 12+800    |             31.00 |         21.90
          2 | kendaraan_mogok | 16+500    |             25.00 |         21.90
         27 | kendaraan_mogok | 39+000    |             22.00 |         21.90
(18 rows)
```

#### BQ09 Unit mana yang belum pernah ditugaskan? (subquery NOT EXISTS)

```sql
SELECT u.kode_unit, u.jenis_unit, u.status_unit
  FROM unit_petugas u
 WHERE NOT EXISTS (SELECT 1 FROM penanganan_laporan pl WHERE pl.id_unit = u.id_unit)
 ORDER BY u.kode_unit;
```

```text
kode_unit | jenis_unit | status_unit 
-----------+------------+-------------
 A01       | ambulans   | siaga
 G04       | derek      | nonaktif
(2 rows)
```

#### BQ10 Berapa rata-rata lama laporan berada di tiap status? (window function LEAD pada riwayat)

```sql
SELECT status_baru AS status, COUNT(*) AS jumlah,
       ROUND(AVG(EXTRACT(EPOCH FROM (berikut - waktu_perubahan)) / 60.0), 1) AS rata_menit
  FROM (SELECT status_baru, waktu_perubahan,
               LEAD(waktu_perubahan) OVER (PARTITION BY id_laporan ORDER BY waktu_perubahan, id_riwayat) AS berikut
          FROM riwayat_status) t
 WHERE berikut IS NOT NULL
 GROUP BY status_baru
 ORDER BY MIN(array_position(ARRAY['baru','menuju_tkp','ditangani','menunggu_approval','disetujui_supervisor'], status_baru));
```

```text
status        | jumlah | rata_menit 
----------------------+--------+------------
 baru                 |     39 |        2.0
 menuju_tkp           |     38 |       20.1
 ditangani            |     37 |       49.1
 menunggu_approval    |     35 |      180.0
 disetujui_supervisor |     31 |      600.0
(5 rows)
```
