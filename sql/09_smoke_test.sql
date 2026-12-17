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
