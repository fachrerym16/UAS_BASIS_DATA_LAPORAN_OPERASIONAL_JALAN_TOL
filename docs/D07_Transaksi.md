# D07 – Skenario Transaksi COMMIT/ROLLBACK/SAVEPOINT

## 18. DML, Transaksi, dan VIEW

| Demo               | Sebelum                         | Operasi                                                                  | Sesudah                                   |
|--------------------|---------------------------------|--------------------------------------------------------------------------|-------------------------------------------|
| D1 DML aman        | 9 kategori                      | INSERT … RETURNING, UPDATE dengan WHERE, cek rujukan, DELETE … RETURNING | 9 kategori                                |
| T1 COMMIT          | laporan 40 baru; unit 212 siaga | tugaskan 212 + status menuju_tkp; COMMIT                                 | menuju_tkp; 212 bertugas; 2 baris riwayat |
| T2 ROLLBACK        | 40 laporan                      | buat laporan (41 di dalam transaksi); ROLLBACK                           | 40 laporan                                |
| T3 transaksi gagal | 40 laporan, 60 penanganan       | buat laporan lalu tugaskan G04 (nonaktif) → ERROR; ROLLBACK              | 40 laporan, 60 penanganan                 |
| T4 SAVEPOINT       | laporan 39: 2 unit              | ubah uraian; SAVEPOINT; tugaskan R01 (3 unit); ROLLBACK TO; COMMIT       | uraian berubah; tetap 2 unit              |

| View                    | Jenis      | Updatable di PostgreSQL                    | Uji                 |
|-------------------------|------------|--------------------------------------------|---------------------|
| v_laporan_aktif         | Sederhana  | Ya, WITH CASCADED CHECK OPTION             | VW-01, VW-02, VW-08 |
| v_detail_laporan        | Join       | Tidak (lebih dari satu tabel)              | VW-04               |
| v_rekap_bulanan         | Agregat    | Tidak                                      | VW-03               |
| v_kinerja_unit_readonly | Hanya-baca | Tidak (DISTINCT/window) + hanya hak SELECT | VW-07, SC-10        |

WITH READ ONLY tidak tersedia di PostgreSQL (VW-05, syntax error). DROP VIEW diuji pada view sementara (VW-06); tabel dasar tetap utuh. Ringkasan output ada di Lampiran B.

## Lampiran B. Output DML dan Transaksi

Output nyata 06_dml_transaksi_view.sql bagian D1 dan T1–T4 (hanya pernyataan transaksi, baris hasil “sebelum/sesudah”, dan pesan error; log lengkap ada di bukti/out_06_transaksi_view.txt). Output bagian view sudah tampil di bab 17–18.

```text
 D1 sebelum |               9
INSERT INTO kategori_kejadian (nama_kategori, sub_kendala) VALUES ('gangguan_lain', 'kabut asap')
UPDATE kategori_kejadian SET sub_kendala = 'asap kebakaran lahan'
DELETE FROM kategori_kejadian WHERE sub_kendala = 'asap kebakaran lahan' RETURNING id_kategori;
 D1 sesudah |               9
 T1 sebelum |         40 | baru           | 212       | siaga
BEGIN;
SELECT fn_tugaskan_unit(40, '212', 'utama', 'Bayu Pratama') AS hasil;
 BERHASIL: unit 212 ditugaskan
SELECT fn_ubah_status(40, 'menuju_tkp', 2, 'Unit 212 berangkat');
COMMIT;
 T1 sesudah COMMIT |         40 | menuju_tkp     | 212       | bertugas
         40 | baru        | menuju_tkp  |                    2 | Unit 212 berangkat
 T2 sebelum |             40
BEGIN;
SELECT fn_buat_laporan(1, 3::SMALLINT, '2026-12-17 07:30', '21+300', 'A', 'Ban pecah (uji rollback)') AS id_baru;
 T2 di dalam transaksi |             41
ROLLBACK;
 T2 setelah ROLLBACK |             40
 T3 sebelum |      40 |         60
BEGIN;
SELECT fn_buat_laporan(1, 4::SMALLINT, '2026-12-17 07:45', '30+100', 'B', 'Mesin mati (uji transaksi gagal)') AS id_baru;
SELECT fn_tugaskan_unit(currval(pg_get_serial_sequence('tol.laporan_kejadian','id_laporan'))::INT,
psql:sql/06_dml_transaksi_view.sql:46: ERROR:  Unit sedang bertugas atau nonaktif
psql:sql/06_dml_transaksi_view.sql:47: ERROR:  current transaction is aborted, commands ignored until end of transaction block
ROLLBACK;
 T3 sesudah ROLLBACK |      40 |         60
 T4 sebelum |         39 | Tabrakan tunggal di KM 16+200 jalur A |           2
BEGIN;
UPDATE laporan_kejadian SET uraian_kejadian = uraian_kejadian || ' (dicek staff)' WHERE id_laporan = 39;
SAVEPOINT sp_setelah_uraian;
SELECT fn_tugaskan_unit(39, 'R01', 'pendukung', 'Deni Kurniawan') AS hasil;
 BERHASIL: unit R01 ditugaskan
 T4 sebelum ROLLBACK TO |           3
ROLLBACK TO SAVEPOINT sp_setelah_uraian;
COMMIT;
 T4 sesudah |         39 | Tabrakan tunggal di KM 16+200 jalur A (dicek staff) |           2
```
