# D06 – VIEW dan Contoh Pemanfaatannya

## 16. Tabel dan View

| Jenis | Objek                                | Fungsi / stakeholder                                                                  |
|-------|--------------------------------------|---------------------------------------------------------------------------------------|
| Tabel | role, pengguna                       | Master pengguna dan hak akses                                                         |
| Tabel | kategori_kejadian, unit_petugas      | Master kategori dan unit                                                              |
| Tabel | laporan_kejadian                     | Transaksi pusat                                                                       |
| Tabel | kendaraan_terlibat, foto_dokumentasi | Detail laporan                                                                        |
| Tabel | penanganan_laporan                   | Entitas asosiatif laporan–unit                                                        |
| Tabel | riwayat_status, approval             | Jejak audit dan persetujuan                                                           |
| View  | v_laporan_aktif                      | Staff/petugas: laporan yang masih di lapangan; updatable + WITH CASCADED CHECK OPTION |
| View  | v_detail_laporan                     | Dashboard monitoring: join laporan, kategori, pelapor, daftar unit                    |
| View  | v_rekap_bulanan                      | Manager: rekap bulanan per kategori (agregat)                                         |
| View  | v_kinerja_unit_readonly              | Akun dashboard: kinerja unit tanpa data pribadi, hanya-baca                           |

Dua view pertama memakai `security_invoker = true` sehingga tunduk pada hak dan RLS pemanggil; dua view agregat berjalan dengan hak pemilik agar akun dashboard tidak perlu akses ke tabel dasar.

Skrip: [sql/04_views.sql](../sql/04_views.sql). Uji view: VW-01 s.d. VW-08.
