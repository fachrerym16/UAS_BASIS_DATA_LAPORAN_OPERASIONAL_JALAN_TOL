parts = ['01_ddl.sql','02_seed.sql','03_functions_triggers.sql','04_views.sql','07_index_optimasi.sql','09_smoke_test.sql']
out = ["-- install.sql : pemasangan lengkap dari skema kosong (gabungan 01, 02, 03, 04, 07, 09).",
       "-- Bisa ditempel utuh ke Supabase SQL Editor atau dijalankan: psql -f install.sql",
       "-- PERINGATAN: menghapus schema tol beserta seluruh isinya lalu membuat ulang.",
       "DROP SCHEMA IF EXISTS tol CASCADE;", ""]
for p in parts:
    out.append(f"-- ================= {p} =================")
    out.append(open('sql/'+p).read())
open('sql/install.sql','w').write("\n".join(out))
