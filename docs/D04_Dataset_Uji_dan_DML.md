# D04 – Dataset Uji dan SQL DML

Data uji sintetis ada di [sql/02_seed.sql](../sql/02_seed.sql) (dibuat deterministik oleh [scripts/gen_seed.py](../scripts/gen_seed.py)): 4 role, 10 pengguna, 9 kategori, 8 unit, 40 laporan, 59 penanganan, 32 kendaraan, 75 foto, 220 riwayat status, 66 approval. Seluruh data fiktif.

Demo DML aman (INSERT … RETURNING, UPDATE dengan WHERE, cek rujukan sebelum DELETE) ada di bagian D1 [sql/06_dml_transaksi_view.sql](../sql/06_dml_transaksi_view.sql); outputnya di [evidence/out_06_transaksi_view.txt](../evidence/out_06_transaksi_view.txt). Test case DML: DM-01 s.d. DM-05 (lihat [D10](D10_Test_Plan_dan_Evidence.md)).
