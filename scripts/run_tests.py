"""Menjalankan seluruh test case dari pemasangan bersih dan menulis evidence.
Setiap test: install.sql + 08_keamanan.sql -> jalankan SQL sebagai akun tertentu -> cek SQLSTATE -> verifikasi."""
import subprocess, json, re, sys, os

PG = ['psql', '-h', '/tmp/pgsock', '-p', '5433', '-d', 'db_tol', '-X']
ENV = dict(os.environ, PGOPTIONS='-c search_path=tol,public')


def psql(sql, user='postgres', stop=True):
    cmd = PG + ['-U', user, '-v', 'VERBOSITY=verbose']
    if stop:
        cmd += ['-v', 'ON_ERROR_STOP=1']
    p = subprocess.run(cmd + ['-c', '\\set VERBOSITY verbose', '-f', '-'], input=sql, text=True,
                       capture_output=True, env=ENV)
    return (p.stdout + p.stderr).strip()


def scalar(sql):
    p = subprocess.run(PG + ['-U', 'postgres', '-tA', '-F', ' | ', '-c', sql], text=True, capture_output=True, env=ENV)
    return ' ; '.join(l for l in p.stdout.strip().splitlines())


def reset():
    subprocess.run(PG + ['-U', 'postgres', '-q', '-v', 'ON_ERROR_STOP=1', '-f', 'sql/install.sql'],
                   capture_output=True, check=True)
    subprocess.run(PG + ['-U', 'postgres', '-q', '-v', 'ON_ERROR_STOP=1', '-f', 'sql/08_keamanan.sql'],
                   capture_output=True, check=True)


# (id, area, jenis, langkah, akun, sql, harapan_error(SQLSTATE atau None), expected_text, verify_sql, verify_expected, cek_output)
T = []
def t(*a, **k):
    T.append(dict(zip(['id', 'area', 'jenis', 'langkah', 'akun', 'sql', 'err', 'expected', 'vsql', 'vexp'], a), **k))

# ---------- Constraint ----------
t('CN-01','Constraint','Positif','Tambah pengguna valid','postgres',
  "INSERT INTO pengguna(id_role,nama_lengkap,username,password_hash) VALUES (1,'Uji Petugas','uji_ops',md5('x'));",
  None,'1 baris bertambah','SELECT COUNT(*) FROM pengguna','11')
t('CN-02','Constraint','Negatif','Username duplikat','postgres',
  "INSERT INTO pengguna(id_role,nama_lengkap,username,password_hash) VALUES (1,'Andi Lain','andi_ops',md5('x'));",
  '23505','Ditolak UNIQUE','SELECT COUNT(*) FROM pengguna','10')
t('CN-03','Constraint','Negatif','Format lokasi_km salah (16.5)','postgres',
  "INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (1,3,'2026-12-17 07:00','16.5','A','uji');",
  '23514','Ditolak CHECK ck_laporan_km',None,None)
t('CN-04','Constraint','Negatif','Jalur selain A/B','postgres',
  "INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (1,3,'2026-12-17 07:00','16+500','C','uji');",
  '23514','Ditolak CHECK ck_laporan_jalur',None,None)
t('CN-05','Constraint','Negatif','Uraian kejadian NULL','postgres',
  "INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (1,3,'2026-12-17 07:00','16+500','A',NULL);",
  '23502','Ditolak NOT NULL',None,None)
t('CN-06','Constraint','Negatif','Golongan kendaraan VI','postgres',
  "INSERT INTO kendaraan_terlibat(id_laporan,jenis_kendaraan,golongan) VALUES (38,'Truk','VI');",
  '23514','Ditolak CHECK ck_kendaraan_golongan',None,None)
t('CN-07','Constraint','Negatif','Waktu selesai lebih awal dari waktu tiba','postgres',
  "UPDATE laporan_kejadian SET waktu_selesai = waktu_tiba_tkp - INTERVAL '10 minutes' WHERE id_laporan = 38;",
  '23514','Ditolak CHECK ck_laporan_selesai','SELECT waktu_selesai IS NULL FROM laporan_kejadian WHERE id_laporan=38','t')
t('CN-08','Constraint','Negatif','Mengisi respon_time_menit secara manual','postgres',
  "UPDATE laporan_kejadian SET respon_time_menit = 1 WHERE id_laporan = 1;",
  '428C9','Ditolak (kolom generated)',None,None)
t('CN-09','Constraint','Negatif','Unit yang sama dua kali pada satu laporan','postgres',
  "INSERT INTO penanganan_laporan(id_laporan,id_unit,peran_unit,nama_petugas_pelaksana) VALUES (39,1,'utama','Andi Saputra');",
  '23505','Ditolak PRIMARY KEY komposit','SELECT COUNT(*) FROM penanganan_laporan WHERE id_laporan=39','2')
t('CN-10','Constraint','Negatif','Penolakan approval tanpa catatan','postgres',
  "INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (35,7,1,'ditolak');",
  '23514','Ditolak CHECK ck_approval_catatan','SELECT status_laporan FROM laporan_kejadian WHERE id_laporan=35','menunggu_approval')
t('CN-11','Constraint','Negatif','Format username tidak valid (spasi, huruf besar)','postgres',
  "INSERT INTO pengguna(id_role,nama_lengkap,username,password_hash) VALUES (1,'Uji','Andi Baru',md5('x'));",
  '23514','Ditolak CHECK ck_pengguna_username',None,None)
# ---------- Relasi ----------
t('RL-01','Relasi','Negatif','Laporan oleh pelapor yang tidak ada','postgres',
  "INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (999,3,'2026-12-17 07:00','16+500','A','uji');",
  '23503','Ditolak FK',None,None)
t('RL-02','Relasi','Negatif','Hapus pengguna yang punya laporan','postgres',
  "DELETE FROM pengguna WHERE id_pengguna = 1;", '23503','Ditolak ON DELETE RESTRICT','SELECT COUNT(*) FROM pengguna','10')
t('RL-03','Relasi','Negatif','Hapus kategori yang masih dipakai','postgres',
  "DELETE FROM kategori_kejadian WHERE id_kategori = 1;", '23503','Ditolak ON DELETE RESTRICT',None,None)
t('RL-04','Relasi','Positif','Hapus kategori yang belum dipakai','postgres',
  "INSERT INTO kategori_kejadian(nama_kategori,sub_kendala) VALUES ('gangguan_lain','uji hapus');\nDELETE FROM kategori_kejadian WHERE sub_kendala='uji hapus';",
  None,'Terhapus','SELECT COUNT(*) FROM kategori_kejadian','9')
t('RL-05','Relasi','Positif','Hapus laporan berstatus baru (CASCADE ke riwayat)','postgres',
  "DELETE FROM laporan_kejadian WHERE id_laporan = 40;", None,'Laporan dan riwayatnya terhapus',
  "SELECT (SELECT COUNT(*) FROM laporan_kejadian WHERE id_laporan=40),(SELECT COUNT(*) FROM riwayat_status WHERE id_laporan=40)",'0 | 0')
t('RL-06','Relasi','Negatif','Hapus laporan yang sudah selesai','postgres',
  "DELETE FROM laporan_kejadian WHERE id_laporan = 1;", 'P0001','Ditolak trigger','SELECT COUNT(*) FROM laporan_kejadian','40')
# ---------- DML ----------
t('DM-01','DML','Positif','INSERT laporan lewat fn_buat_laporan','postgres',
  "SELECT fn_buat_laporan(1, 3::SMALLINT, '2026-12-17 07:00', '21+300', 'A', 'Ban pecah truk') AS id_baru;",
  None,'id 41, status baru, 1 riwayat',
  "SELECT status_laporan,(SELECT COUNT(*) FROM riwayat_status WHERE id_laporan=41) FROM laporan_kejadian WHERE id_laporan=41",'baru | 1')
t('DM-02','DML','Positif','UPDATE aman dengan WHERE dan RETURNING','postgres',
  "UPDATE laporan_kejadian SET uraian_kejadian = 'Kehabisan BBM, menunggu derek' WHERE id_laporan = 38 RETURNING id_laporan, uraian_kejadian;",
  None,'1 baris berubah',"SELECT uraian_kejadian FROM laporan_kejadian WHERE id_laporan=38",'Kehabisan BBM, menunggu derek')
t('DM-03','DML','Negatif','Ubah lokasi laporan yang sudah selesai','postgres',
  "UPDATE laporan_kejadian SET lokasi_km = '1+000' WHERE id_laporan = 1;", 'P0001','Ditolak trigger (terkunci)',None,None)
t('DM-04','DML','Positif','DELETE aman di dalam transaksi dengan verifikasi','postgres',
  "BEGIN;\nSELECT COUNT(*) AS akan_dihapus FROM laporan_kejadian WHERE status_laporan='baru';\nDELETE FROM laporan_kejadian WHERE status_laporan='baru' RETURNING id_laporan;\nCOMMIT;",
  None,'1 baris terhapus','SELECT COUNT(*) FROM laporan_kejadian','39')
t('DM-05','DML','Negatif','INSERT laporan langsung berstatus selesai','postgres',
  "INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian,status_laporan) VALUES (1,3,'2026-12-17 07:00','16+500','A','uji','selesai');",
  'P0001','Ditolak trigger',None,None)
# ---------- DQL ----------
t('DQ-01','DQL','Positif','JOIN + GROUP BY + HAVING unit >= 5 penanganan','postgres',
  "SELECT string_agg(kode_unit, ',' ORDER BY kode_unit) AS unit FROM (SELECT u.kode_unit FROM penanganan_laporan pl JOIN unit_petugas u USING (id_unit) JOIN laporan_kejadian l USING (id_laporan) WHERE pl.peran_unit='utama' AND l.durasi_penanganan_menit IS NOT NULL GROUP BY u.kode_unit HAVING COUNT(*) >= 5) x;",
  None,'211,212,G01,G03',None,None, out='211,212,G01,G03')
t('DQ-02','DQL','Positif','Total view agregat = total tabel','postgres',
  "SELECT (SELECT SUM(jumlah_laporan) FROM v_rekap_bulanan) AS dari_view, (SELECT COUNT(*) FROM laporan_kejadian WHERE status_laporan<>'ditolak') AS dari_tabel;",
  None,'Keduanya 38',"SELECT (SELECT SUM(jumlah_laporan) FROM v_rekap_bulanan),(SELECT COUNT(*) FROM laporan_kejadian WHERE status_laporan<>'ditolak')",'38 | 38')
t('DQ-03','DQL','Positif','Subquery NOT EXISTS unit belum pernah ditugaskan','postgres',
  "SELECT string_agg(kode_unit, ',' ORDER BY kode_unit) AS unit FROM unit_petugas u WHERE NOT EXISTS (SELECT 1 FROM penanganan_laporan p WHERE p.id_unit=u.id_unit);",
  None,'A01,G04',None,None, out='A01,G04')
t('DQ-04','DQL','Positif','Respon time otomatis = hitung manual','postgres',
  "SELECT COUNT(*) AS selisih FROM laporan_kejadian WHERE respon_time_menit IS DISTINCT FROM ROUND(EXTRACT(EPOCH FROM (waktu_tiba_tkp-waktu_lapor))/60.0,2);",
  None,'selisih = 0',None,None, out=' 0')
t('DQ-05','DQL','Negatif','Query kolom yang tidak ada','postgres',
  "SELECT respon_time FROM laporan_kejadian;", '42703','Error kolom tidak dikenal',None,None)
t('DQ-06','DQL','Positif','Filter laporan tertahan > 24 jam','postgres',
  "SELECT COUNT(*) AS n FROM fn_laporan_tertunda('2026-12-17 08:00', 24);", None,'n = 4',None,None, out=' 4')
# ---------- Transaksi ----------
t('TX-01','Transaksi','Positif','BEGIN; UPDATE; COMMIT; lalu ROLLBACK','postgres',
  "BEGIN;\nUPDATE unit_petugas SET posisi_siaga_km='13+000' WHERE kode_unit='211';\nCOMMIT;\nROLLBACK;",
  None,'Perubahan tetap',"SELECT posisi_siaga_km FROM unit_petugas WHERE kode_unit='211'",'13+000')
t('TX-02','Transaksi','Positif','BEGIN; UPDATE; ROLLBACK','postgres',
  "BEGIN;\nUPDATE unit_petugas SET posisi_siaga_km='13+000' WHERE kode_unit='211';\nROLLBACK;",
  None,'Perubahan batal',"SELECT posisi_siaga_km FROM unit_petugas WHERE kode_unit='211'",'12+000')
t('TX-03','Transaksi','Positif','SAVEPOINT lalu ROLLBACK TO','postgres',
  "BEGIN;\nUPDATE unit_petugas SET posisi_siaga_km='13+000' WHERE kode_unit='211';\nSAVEPOINT s1;\nUPDATE unit_petugas SET posisi_siaga_km='27+000' WHERE kode_unit='212';\nROLLBACK TO SAVEPOINT s1;\nCOMMIT;",
  None,'Hanya perubahan pertama tersimpan',"SELECT string_agg(posisi_siaga_km, ',' ORDER BY kode_unit) FROM unit_petugas WHERE kode_unit IN ('211','212')",'13+000,26+000')
t('TX-04','Transaksi','Negatif','ROLLBACK TO savepoint yang tidak ada','postgres',
  "BEGIN;\nROLLBACK TO SAVEPOINT tidak_ada;", '3B001','Error savepoint',None,None)
t('TX-05','Transaksi','Negatif','Transaksi gagal di tengah: laporan + unit nonaktif','postgres',
  "BEGIN;\nSELECT fn_buat_laporan(1, 4::SMALLINT, '2026-12-17 07:45', '30+100', 'B', 'uji gagal');\nSELECT fn_tugaskan_unit(41, 'G04', 'utama', 'Petugas uji');\nCOMMIT;",
  'P0001','Seluruh transaksi batal','SELECT COUNT(*) FROM laporan_kejadian','40')
# ---------- View ----------
t('VW-01','View','Positif','UPDATE melalui view sederhana','postgres',
  "UPDATE v_laporan_aktif SET uraian_kejadian='Mesin mati di bahu jalan' WHERE id_laporan=38;",
  None,'Tabel dasar berubah',"SELECT uraian_kejadian FROM laporan_kejadian WHERE id_laporan=38",'Mesin mati di bahu jalan')
t('VW-02','View','Negatif','WITH CHECK OPTION: status keluar dari view','postgres',
  "UPDATE v_laporan_aktif SET status_laporan='menunggu_approval' WHERE id_laporan=38;",
  '44000','Ditolak CHECK OPTION',"SELECT status_laporan FROM laporan_kejadian WHERE id_laporan=38",'ditangani')
t('VW-03','View','Negatif','UPDATE view agregat','postgres',
  "UPDATE v_rekap_bulanan SET jumlah_laporan=0;", '55000','View tidak updatable',None,None)
t('VW-04','View','Negatif','UPDATE view join','postgres',
  "UPDATE v_detail_laporan SET pelapor='X' WHERE id_laporan=1;", '55000','View tidak updatable',None,None)
t('VW-05','View','Negatif','WITH READ ONLY (sintaks Oracle) di PostgreSQL','postgres',
  "CREATE VIEW v_x AS SELECT * FROM unit_petugas WITH READ ONLY;", '42601','Syntax error: tidak didukung',None,None)
t('VW-06','View','Positif','CREATE lalu DROP VIEW; tabel dasar utuh','postgres',
  "CREATE VIEW v_tmp AS SELECT * FROM unit_petugas;\nDROP VIEW v_tmp;", None,'View hilang, 8 unit tetap',
  "SELECT (SELECT COUNT(*) FROM information_schema.views WHERE table_name='v_tmp'),(SELECT COUNT(*) FROM unit_petugas)",'0 | 8')
t('VW-07','View','Negatif','Akun laporan mengubah view hanya-baca','tol_laporan',
  "UPDATE v_kinerja_unit_readonly SET jumlah_penanganan=0;", '55000','Ditolak (view tidak updatable; akun juga tanpa hak UPDATE)',None,None)
t('VW-08','View','Positif','INSERT laporan baru melalui view sederhana','postgres',
  "INSERT INTO v_laporan_aktif(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (2,7,'2026-12-17 06:30','28+100','B','Ban bekas di lajur 2');",
  None,'Baris masuk, status baru',"SELECT status_laporan,(SELECT COUNT(*) FROM riwayat_status WHERE id_laporan=41) FROM laporan_kejadian WHERE id_laporan=41",'baru | 1')
# ---------- Trigger ----------
t('TR-01','Trigger','Positif','Alur lengkap: tugaskan unit, berangkat, tiba, selesai, approval 2 tahap','postgres',
  "SELECT fn_tugaskan_unit(40,'212','utama','Bayu Pratama');\nSELECT fn_ubah_status(40,'menuju_tkp',2);\nSELECT fn_ubah_status(40,'ditangani',2);\nSELECT fn_ubah_status(40,'menunggu_approval',2);\nINSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (40,7,1,'disetujui');\nINSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (40,9,2,'disetujui');",
  None,'Laporan selesai, 6 riwayat, unit 212 siaga',
  "SELECT l.status_laporan,(SELECT COUNT(*) FROM riwayat_status WHERE id_laporan=40),u.status_unit FROM laporan_kejadian l, unit_petugas u WHERE l.id_laporan=40 AND u.kode_unit='212'",'selesai | 6 | siaga')
t('TR-02','Trigger','Positif','Selesai penanganan: waktu otomatis, riwayat mencatat pengubah, unit dilepas','postgres',
  "SELECT fn_ubah_status(38,'menunggu_approval',3,'Kendaraan sudah diderek');",
  None,'waktu_selesai terisi, pengubah 3, G02 siaga',
  "SELECT l.waktu_selesai IS NOT NULL,(SELECT id_pengguna_pengubah||'/'||catatan FROM riwayat_status WHERE id_laporan=38 ORDER BY id_riwayat DESC LIMIT 1),u.status_unit FROM laporan_kejadian l, unit_petugas u WHERE l.id_laporan=38 AND u.kode_unit='G02'",
  't | 3/Kendaraan sudah diderek | siaga')
t('TR-03','Trigger','Negatif','Lompat status menuju_tkp ke selesai','postgres',
  "UPDATE laporan_kejadian SET status_laporan='selesai' WHERE id_laporan=39;", 'P0001','Ditolak: transisi tidak sah',
  "SELECT status_laporan FROM laporan_kejadian WHERE id_laporan=39",'menuju_tkp')
t('TR-04','Trigger','Negatif','Ubah status approval tanpa baris approval','postgres',
  "UPDATE laporan_kejadian SET status_laporan='disetujui_supervisor' WHERE id_laporan=35;", 'P0001','Ditolak: harus lewat approval',None,None)
t('TR-05','Trigger','Negatif','Approval tahap 2 sebelum tahap 1','postgres',
  "INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (35,9,2,'disetujui');", 'P0001','Ditolak: urutan approval',
  "SELECT COUNT(*) FROM approval WHERE id_laporan=35",'0')
t('TR-06','Trigger','Negatif','Approval tahap 1 oleh petugas operasional','postgres',
  "INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (35,1,1,'disetujui');", 'P0001','Ditolak: role tidak berhak',None,None)
t('TR-07','Trigger','Negatif','Tugaskan unit nonaktif (G04)','postgres',
  "INSERT INTO penanganan_laporan(id_laporan,id_unit,peran_unit,nama_petugas_pelaksana) VALUES (40,8,'utama','Petugas uji');", 'P0001','Ditolak: unit tidak siaga',None,None)
t('TR-08','Trigger','Negatif','Unit utama tidak sesuai kategori (ambulans untuk gangguan)','postgres',
  "INSERT INTO penanganan_laporan(id_laporan,id_unit,peran_unit,nama_petugas_pelaksana) VALUES (40,7,'utama','Petugas uji');", 'P0001','Ditolak: jenis unit tidak sesuai',None,None)
t('TR-09','Trigger','Negatif','Berangkat ke TKP tanpa unit utama','postgres',
  "UPDATE laporan_kejadian SET status_laporan='menuju_tkp' WHERE id_laporan=40;", 'P0001','Ditolak: belum ada unit',None,None)
t('TR-10','Trigger','Negatif','Mengubah riwayat_status','postgres',
  "UPDATE riwayat_status SET catatan='diubah' WHERE id_riwayat=1;", 'P0001','Ditolak: append-only',None,None)
t('TR-11','Trigger','Negatif','Menghapus approval','postgres',
  "DELETE FROM approval WHERE id_approval=1;", 'P0001','Ditolak: append-only','SELECT COUNT(*) FROM approval','66')
t('TR-12','Trigger','Negatif','Pengguna nonaktif membuat laporan','postgres',
  "INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (10,3,'2026-12-17 07:00','16+500','A','uji');",
  'P0001','Ditolak: pelapor tidak aktif',None,None)
t('TR-13','Trigger','Positif','Supervisor menolak laporan','postgres',
  "INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan,catatan) VALUES (35,7,1,'ditolak','Foto tidak terbaca');",
  None,'Status ditolak, riwayat mencatat supervisor',
  "SELECT l.status_laporan,(SELECT id_pengguna_pengubah||'/'||catatan FROM riwayat_status WHERE id_laporan=35 ORDER BY id_riwayat DESC LIMIT 1) FROM laporan_kejadian l WHERE id_laporan=35",
  'ditolak | 7/Foto tidak terbaca')
t('TR-14','Trigger','Negatif','Waktu lapor di masa depan','postgres',
  "INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (1,3,LOCALTIMESTAMP + INTERVAL '1 day','16+500','A','uji');",
  'P0001','Ditolak trigger',None,None)
# ---------- Exception ----------
t('EX-01','Exception','Negatif','fn_buat_laporan dengan pelapor tidak terdaftar','postgres',
  "SELECT fn_buat_laporan(999, 3::SMALLINT, '2026-12-17 07:00', '21+300', 'A', 'uji');", '23503','Pesan ramah: pelapor/kategori tidak terdaftar',
  'SELECT COUNT(*) FROM laporan_kejadian','40')
t('EX-02','Exception','Negatif','fn_buat_laporan dengan format KM salah','postgres',
  "SELECT fn_buat_laporan(1, 3::SMALLINT, '2026-12-17 07:00', 'KM21', 'A', 'uji');", '23514','Pesan ramah: format KM/jalur',None,None)
t('EX-03','Exception','Negatif','fn_tugaskan_unit duplikat (ditangkap handler)','postgres',
  "SELECT fn_tugaskan_unit(39, '211', 'utama', 'Andi Saputra') AS hasil;", None,'Pesan GAGAL tanpa error',
  'SELECT COUNT(*) FROM penanganan_laporan WHERE id_laporan=39','2', out='GAGAL')
t('EX-04','Exception','Negatif','fn_tugaskan_unit untuk kode unit tidak ada','postgres',
  "SELECT fn_tugaskan_unit(40, 'X99', 'utama', 'uji');", 'P0002','NO_DATA_FOUND diterjemahkan',None,None)
t('EX-05','Exception','Negatif','fn_ubah_status untuk laporan tidak ada','postgres',
  "SELECT fn_ubah_status(999, 'menuju_tkp', 1);", 'P0002','Error laporan tidak ditemukan',None,None)
t('EX-06','Exception','Negatif','fn_rekap_respon_unit dengan periode terbalik','postgres',
  "SELECT * FROM fn_rekap_respon_unit('2026-12-31','2026-09-01');", '22023','Error periode tidak valid',None,None)
# ---------- Cursor ----------
t('CR-01','Cursor','Positif','Rekap respon per unit Sep-Des 2026','postgres',
  "SELECT * FROM fn_rekap_respon_unit('2026-09-01','2026-12-31');", None,'6 unit; 211: 6 penanganan, 3 melewati batas',
  "SELECT COUNT(*) FROM fn_rekap_respon_unit('2026-09-01','2026-12-31')",'6', out='211       | patroli    |                 6 |             28.67 |             43.00 |              3')
t('CR-02','Cursor','Positif','Rekap periode tanpa data','postgres',
  "SELECT COUNT(*) AS jumlah_baris FROM fn_rekap_respon_unit('2025-01-01','2025-12-31');", None,'0 baris tanpa error',None,None, out=' 0')
t('CR-03','Cursor','Positif','Cursor berparameter: ambang 200 jam','postgres',
  "SELECT COUNT(*) AS n FROM fn_laporan_tertunda('2026-12-17 08:00', 200);", None,'0 baris',None,None, out=' 0')
# ---------- Keamanan ----------
t('SC-01','Keamanan','Positif','Petugas membaca laporan (RLS: hanya miliknya)','andi_ops',
  "SELECT COUNT(*) AS n, COUNT(*) FILTER (WHERE id_pengguna_pelapor <> 1) AS milik_orang_lain FROM laporan_kejadian;", None,'7 baris, 0 milik orang lain',
  None,None, out='7 |                0')
t('SC-02','Keamanan','Negatif','Petugas membaca kolom password_hash','andi_ops',
  "SELECT password_hash FROM pengguna;", '42501','Ditolak (hak kolom)',None,None)
t('SC-03','Keamanan','Negatif','Petugas menghapus laporan','andi_ops',
  "DELETE FROM laporan_kejadian WHERE id_laporan=39;", '42501','Ditolak',None,None)
t('SC-04','Keamanan','Negatif','Petugas mengubah laporan milik petugas lain','andi_ops',
  "UPDATE laporan_kejadian SET uraian_kejadian='diubah andi' WHERE id_laporan=34;", None,'0 baris berubah (RLS)',
  "SELECT uraian_kejadian <> 'diubah andi' FROM laporan_kejadian WHERE id_laporan=34",'t', out='UPDATE 0')
t('SC-05','Keamanan','Negatif','Petugas mencatat approval','andi_ops',
  "INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (37,7,1,'disetujui');", '42501','Ditolak',None,None)
t('SC-06','Keamanan','Positif','Petugas membuat laporan sendiri lewat function','andi_ops',
  "SELECT fn_buat_laporan(1, 3::SMALLINT, '2026-12-17 07:00', '21+300', 'A', 'Ban pecah') AS id_baru;", None,'Berhasil',
  'SELECT id_pengguna_pelapor FROM laporan_kejadian WHERE id_laporan=41','1')
t('SC-07','Keamanan','Negatif','Petugas membuat laporan atas nama petugas lain','andi_ops',
  "INSERT INTO laporan_kejadian(id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian) VALUES (2,3,'2026-12-17 07:00','16+500','A','uji');",
  '42501','Ditolak RLS',None,None)
t('SC-08','Keamanan','Positif','Supervisor menyetujui tahap 1','gita_spv',
  "INSERT INTO approval(id_laporan,id_pengguna_penyetuju,tahap,keputusan) VALUES (37,7,1,'disetujui');", None,'Status disetujui_supervisor',
  'SELECT status_laporan FROM laporan_kejadian WHERE id_laporan=37','disetujui_supervisor')
t('SC-09','Keamanan','Negatif','Supervisor mengubah laporan','gita_spv',
  "UPDATE laporan_kejadian SET uraian_kejadian='x' WHERE id_laporan=37;", '42501','Ditolak',None,None)
t('SC-10','Keamanan','Positif','Akun laporan membaca view agregat','tol_laporan',
  "SELECT COUNT(*) AS n FROM v_kinerja_unit_readonly;", None,'n = 6',None,None, out=' 6')
t('SC-11','Keamanan','Negatif','Akun laporan membaca tabel laporan_kejadian','tol_laporan',
  "SELECT * FROM laporan_kejadian;", '42501','Ditolak',None,None)
t('SC-12','Keamanan','Negatif','Staff mencoba DROP TABLE','eka_staff',
  "DROP TABLE approval;", '42501','Ditolak (bukan pemilik)','SELECT COUNT(*) FROM approval','66')
t('SC-13','Keamanan','Negatif','Teks injeksi lewat parameter function','eka_staff',
  "SELECT fn_buat_laporan(1, 7::SMALLINT, '2026-12-17 07:00', '5+000', 'A', 'x''); DROP TABLE tol.approval; --') AS id_baru;",
  None,'Disimpan sebagai teks, tabel tetap ada',"SELECT (SELECT COUNT(*) FROM approval),(SELECT uraian_kejadian FROM laporan_kejadian WHERE id_laporan=41)",
  "66 | x'); DROP TABLE tol.approval; --")
t('SC-14','Keamanan','Negatif','Staff menghapus laporan selesai (punya hak, dilarang aturan)','eka_staff',
  "DELETE FROM laporan_kejadian WHERE id_laporan=1;", 'P0001','Ditolak trigger',None,None)
# ---------- Integritas ----------
t('IN-01','Integritas','Positif','Tidak ada penanganan yatim','postgres',
  "SELECT COUNT(*) AS yatim FROM penanganan_laporan p LEFT JOIN laporan_kejadian l USING (id_laporan) WHERE l.id_laporan IS NULL;", None,'yatim = 0',None,None, out=' 0')
t('IN-02','Integritas','Positif','Status akhir = riwayat terakhir setelah alur lengkap','postgres',
  "SELECT fn_tugaskan_unit(40,'212','utama','Bayu Pratama');\nSELECT fn_ubah_status(40,'menuju_tkp',2);\nSELECT COUNT(*) AS beda FROM laporan_kejadian l WHERE l.status_laporan <> (SELECT status_baru FROM riwayat_status r WHERE r.id_laporan=l.id_laporan ORDER BY waktu_perubahan DESC, id_riwayat DESC LIMIT 1);",
  None,'beda = 0',None,None, out=' 0')
t('IN-03','Integritas','Negatif','Laporan dengan kategori tidak ada','postgres',
  "UPDATE laporan_kejadian SET id_kategori=99 WHERE id_laporan=40;", '23503','Ditolak FK',None,None)
# ---------- Pemulihan ----------
t('RC-01','Pemulihan','Positif','DELETE salah di dalam transaksi lalu ROLLBACK','postgres',
  "BEGIN;\nDELETE FROM kendaraan_terlibat;\nSELECT COUNT(*) AS saat_terhapus FROM kendaraan_terlibat;\nROLLBACK;", None,'32 baris kembali',
  'SELECT COUNT(*) FROM kendaraan_terlibat','32')
t('RC-02','Pemulihan','Positif','Pulihkan baris terhapus permanen dari tabel cadangan','postgres',
  "CREATE TABLE bak_kendaraan AS SELECT * FROM kendaraan_terlibat;\nDELETE FROM kendaraan_terlibat WHERE id_laporan = 4;\nSELECT COUNT(*) AS setelah_hapus FROM kendaraan_terlibat;\nINSERT INTO kendaraan_terlibat OVERRIDING SYSTEM VALUE SELECT * FROM bak_kendaraan b WHERE b.id_laporan = 4;\nDROP TABLE bak_kendaraan;",
  None,'32 baris kembali','SELECT COUNT(*) FROM kendaraan_terlibat','32')


def code_of(out):
    m = re.search(r'ERROR:\s+([0-9A-Z]{5}):', out)
    return m.group(1) if m else None


results = []
only = sys.argv[1:]
for tc in T:
    if only and tc['id'] not in only:
        continue
    reset()
    out = psql(tc['sql'], tc['akun'])
    got = code_of(out)
    ok = (got == tc['err'])
    actual = (f"ERROR {got}: " + re.search(r'ERROR:\s+[0-9A-Z]{5}:\s*(.*)', out).group(1)) if got else 'Tanpa error'
    if tc.get('out'):
        ok = ok and tc['out'] in out
        if tc['out'] in out:
            actual += f"; output memuat {tc['out'].strip()}"
    v = None
    if tc['vsql']:
        v = scalar(tc['vsql'])
        ok = ok and v == tc['vexp']
        actual += f"; verifikasi: {v}"
    tc.update(output=out, actual=actual, verifikasi=v, status='PASS' if ok else 'FAIL', sqlstate=got)
    results.append(tc)
    print(tc['id'], tc['status'], actual[:150])

json.dump(results, open('bukti/test_results.json', 'w'), indent=1, ensure_ascii=False)
print(sum(r['status'] == 'PASS' for r in results), '/', len(results), 'PASS')
