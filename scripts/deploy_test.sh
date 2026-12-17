#!/bin/bash
# Uji deployment: pasang dari database kosong dua kali, bandingkan checksum, pasang ulang di atas yang ada,
# backup pg_dump lalu pulihkan ke database lain dan bandingkan checksum.
P="psql -h /tmp/pgsock -p 5433 -U postgres -X"
checksum() {  # $1 = database
  for t in role pengguna kategori_kejadian unit_petugas laporan_kejadian kendaraan_terlibat foto_dokumentasi penanganan_laporan riwayat_status approval; do
    echo "$t $($P -d $1 -tAc "SELECT md5(string_agg(t::text, '|' ORDER BY t::text)) FROM tol.$t t")"
  done
}
echo "### Lingkungan"
$P -d postgres -tAc "SELECT version()"
for i in 1 2; do
  echo; echo "### PASANG ke-$i dari database kosong (install.sql + 08_keamanan.sql)"
  $P -d postgres -qc "DROP DATABASE IF EXISTS db_deploy" -qc "CREATE DATABASE db_deploy"
  $P -d db_deploy -q -v ON_ERROR_STOP=1 -f sql/install.sql 2>&1 | grep -v NOTICE | sed -n '/cek/,$p'
  $P -d db_deploy -q -v ON_ERROR_STOP=1 -f sql/08_keamanan.sql > /dev/null && echo "08_keamanan.sql: OK"
  checksum db_deploy > /tmp/ck_$i.txt; cat /tmp/ck_$i.txt
done
cmp -s /tmp/ck_1.txt /tmp/ck_2.txt && echo "CHECKSUM PASANG 1 DAN 2 IDENTIK" || echo "CHECKSUM BERBEDA"
echo; echo "### Pasang ulang di atas database yang sudah berisi (install.sql dijalankan lagi)"
$P -d db_deploy -q -c "SELECT tol.fn_buat_laporan(1,3::SMALLINT,'2026-12-17 07:00','1+000','A','data tambahan sebelum pasang ulang')" > /dev/null
$P -d db_deploy -q -v ON_ERROR_STOP=1 -f sql/install.sql 2>&1 | grep -v NOTICE | sed -n '/cek/,$p'
echo; echo "### Backup (pg_dump schema tol) lalu pulihkan ke database db_pulih"
pg_dump -h /tmp/pgsock -p 5433 -U postgres -d db_deploy -n tol -Fc -f /tmp/tol_backup.dump && ls -l /tmp/tol_backup.dump | awk '{print "ukuran backup:", $5, "byte"}'
$P -d postgres -qc "DROP DATABASE IF EXISTS db_pulih" -qc "CREATE DATABASE db_pulih"
pg_restore -h /tmp/pgsock -p 5433 -U postgres -d db_pulih /tmp/tol_backup.dump 2>&1 | grep -v "role .* does not exist" | head -5
checksum db_deploy > /tmp/ck_a.txt; checksum db_pulih > /tmp/ck_b.txt
echo "--- checksum asli"; cat /tmp/ck_a.txt
echo "--- checksum hasil pemulihan"; cat /tmp/ck_b.txt
cmp -s /tmp/ck_a.txt /tmp/ck_b.txt && echo "DATA HASIL PEMULIHAN IDENTIK" || echo "DATA BERBEDA"
echo "--- smoke test pada db_pulih"
$P -d db_pulih -f sql/09_smoke_test.sql 2>&1 | sed -n '/cek/,$p'
