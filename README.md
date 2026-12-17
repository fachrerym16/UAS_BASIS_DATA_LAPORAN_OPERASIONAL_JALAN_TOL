# Sistem Laporan Operasional Jalan Tol — Database Engineering Project

Portofolio mata kuliah **INF209 Basis Data** (UAS semester gasal 2026/2027), Program Studi Informatika.

Basis data untuk menggantikan rekap Excel laporan kejadian di jalan tol (kecelakaan, kendaraan mogok, gangguan lain):
unit penanganan dicatat atomik, respon time dan durasi dihitung otomatis oleh DBMS, setiap perubahan status tercatat,
approval berjenjang supervisor → manager ditegakkan trigger, dan akses dibatasi per peran.

![ERD logikal](erd/erd_logikal.png)

## Ringkasan teknis
| Aspek | Isi |
|---|---|
| DBMS | PostgreSQL 15+ / Supabase (diuji pada PostgreSQL 16.15) |
| Skema | 10 tabel, 12 foreign key, 20 CHECK, generated column |
| Objek lanjut | 4 view, 11 trigger, 15 function PL/pgSQL (2 cursor), Row Level Security, 5 role |
| Optimasi | 3 indeks; EXPLAIN (ANALYZE, BUFFERS) sebelum–sesudah pada 200.000 baris |
| Pengujian | 83/83 test case PASS (positif dan negatif), deployment dari nol dapat direproduksi |
| Data | Seluruhnya sintetis, tidak ada data operasional atau data pribadi nyata |

## Dokumentasi
| Kode | Dokumen |
|---|---|
| D01 | [Deskripsi kasus, kebutuhan, stakeholder, aturan bisnis](docs/D01_Kasus_Kebutuhan_Stakeholder_Aturan_Bisnis.md) |
| D02 | [ERD, skema relasional, kamus data, normalisasi 3NF](docs/D02_ERD_Skema_Kamus_Data_Normalisasi.md) |
| D03 | [SQL DDL dan constraint](docs/D03_DDL_dan_Constraint.md) |
| D04 | [Dataset uji dan DML](docs/D04_Dataset_Uji_dan_DML.md) |
| D05 | [Query SQL dan hasil eksekusi](docs/D05_Query_SQL_dan_Hasil.md) |
| D06 | [VIEW dan pemanfaatannya](docs/D06_VIEW.md) |
| D07 | [Transaksi COMMIT/ROLLBACK/SAVEPOINT](docs/D07_Transaksi.md) |
| D08 | [Index dan execution plan before–after](docs/D08_Index_Execution_Plan.md) |
| D09 | [Trigger, function, cursor, exception (PL/pgSQL)](docs/D09_Fitur_Lanjut_PLpgSQL.md) |
| D10 | [Test plan, evidence, kontrol akses, recovery](docs/D10_Test_Plan_dan_Evidence.md) |
| D11 | Laporan teknis lengkap: `docs/Laporan_Teknis_Laporan_Operasional_Tol.pdf` |

## Struktur repositori
```text
docs/       D01–D10 (Markdown) dan laporan teknis PDF
erd/        ERD konseptual dan logikal (PNG + sumber Graphviz .dot)
sql/        01_ddl … 09_smoke_test, install.sql
evidence/   output eksekusi nyata, hasil 83 test case (test_results.json)
scripts/    run_tests.py, deploy_test.sh, gen_seed.py, build_install.py
```

## Cara menjalankan
**Supabase:** SQL Editor → tempel isi `sql/install.sql` → Run (hasil akhir 12 baris `LULUS`) → tempel
`sql/08_keamanan.sql` setelah mengganti semua `GANTI_PASSWORD_*` → Run.
Jalankan `sql/06_dml_transaksi_view.sql` per blok karena blok T3 sengaja gagal untuk membuktikan atomisitas.

**psql:**
```bash
psql "$DATABASE_URL" -f sql/install.sql
psql "$DATABASE_URL" -f sql/08_keamanan.sql
psql "$DATABASE_URL" -f sql/05_query_portofolio.sql
```
Pengujian otomatis (`scripts/run_tests.py`) memakai server PostgreSQL lokal; sesuaikan variabel koneksi di skrip.

## Tim
| Nama | NIM | Peran |
|---|---|---|
| Fachrery Muhammad | 2025071035 | Analisis kebutuhan, ERD & normalisasi, PL/pgSQL (trigger, function, cursor, exception), optimasi indeks |
| Raditya Silvano | 2025071023 | DDL & data uji, portofolio query, VIEW & transaksi, test plan & evidence |

Dosen pengampu: Riny Nurhajati, S.T., M.T.I.

## Publikasi
- Artikel Medium: https://medium.com/@radityavano08/merancang-sistem-laporan-operasional-jalan-tol-dengan-postgresql-77bb2bc2b723?postPublishedType=repub)
- LinkedIn Project: https://www.linkedin.com/posts/raditya-radius-silvano-41911337a_basisdata-postgresql-sql-share-7539321043484827650-r7ik/?utm_source=share&utm_medium=member_desktop&rcm=ACoAADq8hYMBr3adTO6BFVXFWc7ndTbCFGdG5nI

## Catatan
Password pada `08_keamanan.sql` berupa placeholder untuk lab. Jangan pernah menyimpan connection string atau password
asli di repositori ini.
