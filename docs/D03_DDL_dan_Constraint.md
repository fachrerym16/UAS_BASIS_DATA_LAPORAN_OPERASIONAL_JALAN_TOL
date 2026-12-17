# D03 – SQL DDL dan Constraint

## 15. Implementasi di PostgreSQL / Supabase

| Urutan | Skrip                     | Isi                                                                                                                        |
|--------|---------------------------|----------------------------------------------------------------------------------------------------------------------------|
| 1      | 01_ddl.sql                | Schema tol, 10 tabel, PK/FK/UNIQUE/CHECK/NOT NULL, generated column, indeks FK, contoh ALTER TABLE                         |
| 2      | 02_seed.sql               | Data uji sintetis (40 laporan, 59 penanganan, 32 kendaraan, 75 foto, 220 riwayat, 66 approval), dimasukkan sebelum trigger |
| 3      | 03_functions_triggers.sql | 11 trigger, 15 function PL/pgSQL, cursor, exception handling                                                               |
| 4      | 04_views.sql              | 4 view                                                                                                                     |
| 5      | 07_index_optimasi.sql     | 3 indeks optimasi                                                                                                          |
| 6      | 09_smoke_test.sql         | 12 pemeriksaan otomatis                                                                                                    |
| 1–6    | install.sql               | Gabungan langkah 1–6 diawali DROP SCHEMA tol CASCADE; dapat ditempel utuh ke Supabase SQL Editor                           |
| 7      | 08_keamanan.sql           | Role, akun uji, GRANT, Row Level Security (dijalankan terpisah sebagai postgres)                                           |
| —      | 05, 06, 07b               | Portofolio query, demo DML/transaksi/view, benchmark EXPLAIN                                                               |

Seluruh objek berada di schema `tol`, bukan `public`, agar pemasangan ulang tidak menyentuh tabel lain di proyek Supabase dan tabel tidak otomatis terekspos oleh API data Supabase. Function dikunci dengan `SET search_path = tol, pg_temp` karena SQL Editor Supabase memakai search_path `public` (lihat Analisis Masalah).

Skrip lengkap: [sql/01_ddl.sql](../sql/01_ddl.sql); pemasangan sekali jalan: [sql/install.sql](../sql/install.sql).
