"""Membuat 02_seed.sql (data sintetis, deterministik dengan seed tetap)."""
import random, datetime as dt

random.seed(209)
out = []
w = out.append
w("-- 02_seed.sql : data uji SINTETIS (bukan data operasional nyata).")
w("-- Dijalankan SEBELUM trigger dipasang karena berisi data historis yang statusnya sudah lanjut.")
w("SET search_path TO tol, public;")
w("BEGIN;")

roles = [
    ('petugas_operasional', 'Input laporan, update status lapangan, unggah foto'),
    ('staff_officer', 'Monitor, review, edit, hapus laporan salah input, ekspor rekap'),
    ('supervisor', 'Approval tahap 1'),
    ('manager', 'Approval tahap akhir dan rekap periodik'),
]
w("INSERT INTO role (id_role, nama_role, deskripsi_hak_akses) OVERRIDING SYSTEM VALUE VALUES")
w(",\n".join(f"({i},'{n}','{d}')" for i, (n, d) in enumerate(roles, 1)) + ";")

users = [  # nama, username, role, hp, unit_kerja, aktif
    ('Andi Saputra', 'andi_ops', 1, '081200000001', 'Patroli 211', True),
    ('Bayu Pratama', 'bayu_ops', 1, '081200000002', 'Patroli 212', True),
    ('Citra Lestari', 'citra_ops', 1, '081200000003', 'Derek', True),
    ('Deni Kurniawan', 'deni_ops', 1, '081200000004', 'Rescue', True),
    ('Eka Wulandari', 'eka_staff', 2, '081200000005', 'Traffic Management', True),
    ('Fikri Hidayat', 'fikri_staff', 2, '081200000006', 'Traffic Management', True),
    ('Gita Permata', 'gita_spv', 3, '081200000007', 'Traffic Management', True),
    ('Hadi Santoso', 'hadi_spv', 3, '081200000008', 'Traffic Management', True),
    ('Indra Wijaya', 'indra_mgr', 4, '081200000009', 'Operasi', True),
    ('Joko Susilo', 'joko_ops', 1, '081200000010', 'Patroli 211', False),
]
w("INSERT INTO pengguna (id_pengguna,id_role,nama_lengkap,username,password_hash,no_hp,unit_kerja,status_aktif,created_at) OVERRIDING SYSTEM VALUE VALUES")
w(",\n".join(
    f"({i},{r},'{n}','{u}',md5('uji-lab-{u}'),'{h}','{k}',{str(a).upper()},'2026-08-01 08:00:00')"
    for i, (n, u, r, h, k, a) in enumerate(users, 1)) + ";")

kategori = [
    ('kecelakaan', 'tabrakan tunggal'), ('kecelakaan', 'tabrakan beruntun'),
    ('kendaraan_mogok', 'ban pecah'), ('kendaraan_mogok', 'mesin mati'),
    ('kendaraan_mogok', 'kehabisan BBM'), ('kendaraan_mogok', 'overheat'),
    ('gangguan_lain', 'benda di jalan'), ('gangguan_lain', 'genangan air'),
    ('gangguan_lain', 'hewan melintas'),
]
w("INSERT INTO kategori_kejadian (id_kategori,nama_kategori,sub_kendala) OVERRIDING SYSTEM VALUE VALUES")
w(",\n".join(f"({i},'{a}','{b}')" for i, (a, b) in enumerate(kategori, 1)) + ";")

units = [  # kode, jenis, posisi, status
    ('211', 'patroli', '12+000'), ('212', 'patroli', '26+000'),
    ('G01', 'derek', '8+000'), ('G02', 'derek', '20+000'), ('G03', 'derek', '33+000'),
    ('R01', 'rescue', '16+000'), ('A01', 'ambulans', '18+000'), ('G04', 'derek', '30+000'),
]
unit_status = {i: 'siaga' for i in range(1, 9)}
unit_status[8] = 'nonaktif'

cocok = {  # kategori -> unit yang sesuai (utama, pendukung)
    'kecelakaan': ([1, 2, 6], [3, 4, 5]),
    'kendaraan_mogok': ([3, 4, 5], [1, 2]),
    'gangguan_lain': ([1, 2], [6]),
}
petugas_unit = {1: 'Andi Saputra', 2: 'Bayu Pratama', 3: 'Citra Lestari', 4: 'Rudi Hartono',
                5: 'Sigit Prasetyo', 6: 'Deni Kurniawan'}
pelapor_by_unit = {1: 1, 2: 2, 3: 3, 4: 3, 5: 3, 6: 4}

# status akhir yang diinginkan untuk 40 laporan (urut waktu)
statuses = ['selesai'] * 31 + ['ditolak'] * 2 + ['disetujui_supervisor'] * 2 + \
           ['menunggu_approval'] * 2 + ['ditangani', 'menuju_tkp', 'baru']
# laporan paling baru diberi status yang masih berjalan
tail = ['disetujui_supervisor', 'menunggu_approval', 'disetujui_supervisor', 'menunggu_approval',
        'ditangani', 'menuju_tkp', 'baru']
head = ['selesai'] * 31 + ['ditolak'] * 2
random.shuffle(head)
order = head + tail
names = ['Ahmad Fauzi', 'Budi Hartono', 'Dewi Anggraini', 'Fajar Ramadhan', 'Lina Marlina',
         'Rina Susanti', 'Teguh Wibowo', 'Yusuf Maulana', 'Sinta Ayu', 'Rahmat Hidayat']
jenis_kend = [('Toyota Avanza', 'I'), ('Honda Brio', 'I'), ('Mitsubishi Xpander', 'I'),
              ('Suzuki Carry Pickup', 'I'), ('Truk engkel', 'II'), ('Truk tronton', 'III'),
              ('Bus pariwisata', 'I'), ('Truk trailer', 'V'), ('Truk gandeng', 'IV')]

lap, kend, foto, pen, riw, appr = [], [], [], [], [], []
start = dt.datetime(2026, 9, 1, 6, 0)
foto_n = 0
for i, st in enumerate(order, 1):
    if i <= 33:
        t = start + dt.timedelta(days=(i - 1) * 3, hours=random.randint(0, 15), minutes=random.randint(0, 59))
    else:  # laporan aktif: 10–16 Desember 2026
        t = dt.datetime(2026, 12, 10 + (i - 34), 7 + i % 9, random.randint(0, 59))
    kat_id = random.choices(range(1, 10), weights=[3, 1, 3, 3, 2, 2, 2, 1, 1])[0]
    kat = kategori[kat_id - 1][0]
    km = f"{random.randint(0, 39)}+{random.choice([0, 100, 200, 300, 400, 500, 600, 700, 800, 900]):03d}"
    jalur = random.choice('AB')
    utama = random.choice(cocok[kat][0])
    pelapor = pelapor_by_unit[utama]
    uraian = f"{kategori[kat_id-1][1].capitalize()} di KM {km} jalur {jalur}"
    steps = ['baru', 'menuju_tkp', 'ditangani', 'menunggu_approval', 'disetujui_supervisor', 'selesai']
    if st == 'ditolak':
        upto = ['baru', 'menuju_tkp', 'ditangani', 'menunggu_approval', 'ditolak']
    else:
        upto = steps[:steps.index(st) + 1]
    respon = random.randint(6, 44) if kat != 'kecelakaan' else random.randint(5, 25)
    durasi = random.randint(12, 95)
    tiba = t + dt.timedelta(minutes=respon) if 'ditangani' in upto else None
    selesai = tiba + dt.timedelta(minutes=durasi) if 'menunggu_approval' in upto else None
    f = lambda x: f"'{x:%Y-%m-%d %H:%M:%S}'" if x else 'NULL'
    lap.append(f"({i},{pelapor},{kat_id},{f(t)},'{km}','{jalur}','{uraian}','{st}',{f(tiba)},{f(selesai)},{f(t)})")
    # unit
    if 'menuju_tkp' in upto:
        pen.append((i, utama, 'utama', petugas_unit[utama], t + dt.timedelta(minutes=1)))
        if kat == 'kecelakaan' or random.random() < 0.3:
            pend = random.choice([u for u in cocok[kat][1] if u != utama])
            pen.append((i, pend, 'pendukung', petugas_unit[pend], t + dt.timedelta(minutes=3)))
        if st in ('menuju_tkp', 'ditangani'):
            for p in pen:
                if p[0] == i:
                    unit_status[p[1]] = 'bertugas'
    # kendaraan terlibat
    if kat != 'gangguan_lain':
        nk = random.randint(2, 3) if kategori[kat_id - 1][1] == 'tabrakan beruntun' else 1
        for _ in range(nk):
            jk, gol = random.choice(jenis_kend)
            nm = random.choice(names)
            kend.append(f"({i},'{jk}','B {random.randint(1000,9999)} {random.choice(['SJT','UXA','TKR','KLP','WRN'])}',"
                        f"'{gol}','{nm}','0813{random.randint(10000000,99999999)}')")
    # foto
    if tiba:
        foto_n += 1
        foto.append(f"({i},{pelapor},'laporan/{i}/tiba_{foto_n}.jpg',{f(tiba)},'tiba_tkp')")
    if selesai:
        foto_n += 1
        foto.append(f"({i},{pelapor},'laporan/{i}/selesai_{foto_n}.jpg',{f(selesai)},'selesai')")
    # riwayat + approval
    times = {'baru': t, 'menuju_tkp': t + dt.timedelta(minutes=2), 'ditangani': tiba,
             'menunggu_approval': selesai}
    spv = random.choice([7, 8])
    t_spv = (selesai + dt.timedelta(hours=random.randint(1, 5))) if selesai else None
    t_mgr = (t_spv + dt.timedelta(hours=random.randint(2, 20))) if t_spv else None
    prev = None
    for s in upto:
        if s == 'disetujui_supervisor':
            tm, who, cat = t_spv, spv, 'Disetujui tahap 1'
            appr.append(f"({i},{spv},1,'disetujui',NULL,{f(t_spv)})")
        elif s == 'selesai':
            tm, who, cat = t_mgr, 9, 'Disetujui tahap akhir'
            appr.append(f"({i},9,2,'disetujui',NULL,{f(t_mgr)})")
        elif s == 'ditolak':
            tm, who, cat = t_spv, spv, 'Foto selesai tidak sesuai lokasi'
            appr.append(f"({i},{spv},1,'ditolak','Foto selesai tidak sesuai lokasi',{f(t_spv)})")
        else:
            tm, who, cat = times[s], pelapor, None
        riw.append(f"({i},{('NULL' if prev is None else repr(prev))},'{s}',{f(tm)},{who},{('NULL' if cat is None else repr(cat))})")
        prev = s

w("INSERT INTO unit_petugas (id_unit,kode_unit,jenis_unit,posisi_siaga_km,status_unit) OVERRIDING SYSTEM VALUE VALUES")
w(",\n".join(f"({i},'{k}','{j}','{p}','{unit_status[i]}')" for i, (k, j, p) in enumerate(units, 1)) + ";")
w("INSERT INTO laporan_kejadian (id_laporan,id_pengguna_pelapor,id_kategori,waktu_lapor,lokasi_km,lokasi_jalur,uraian_kejadian,status_laporan,waktu_tiba_tkp,waktu_selesai,created_at) OVERRIDING SYSTEM VALUE VALUES")
w(",\n".join(lap) + ";")
w("INSERT INTO penanganan_laporan (id_laporan,id_unit,peran_unit,nama_petugas_pelaksana,waktu_ditugaskan) VALUES")
w(",\n".join(f"({a},{b},'{c}','{d}','{e:%Y-%m-%d %H:%M:%S}')" for a, b, c, d, e in pen) + ";")
w("INSERT INTO kendaraan_terlibat (id_laporan,jenis_kendaraan,nomor_polisi,golongan,nama_pelapor,no_hp_pelapor) VALUES")
w(",\n".join(kend) + ";")
w("INSERT INTO foto_dokumentasi (id_laporan,id_pengguna_pengunggah,url_file,timestamp_foto,tahap_dokumentasi) VALUES")
w(",\n".join(foto) + ";")
w("INSERT INTO riwayat_status (id_laporan,status_lama,status_baru,waktu_perubahan,id_pengguna_pengubah,catatan) VALUES")
w(",\n".join(riw) + ";")
w("INSERT INTO approval (id_laporan,id_pengguna_penyetuju,tahap,keputusan,catatan,waktu_keputusan) VALUES")
w(",\n".join(appr) + ";")
# sinkronkan sequence identity
for tbl, col in [('role', 'id_role'), ('pengguna', 'id_pengguna'), ('kategori_kejadian', 'id_kategori'),
                 ('unit_petugas', 'id_unit'), ('laporan_kejadian', 'id_laporan')]:
    w(f"SELECT setval(pg_get_serial_sequence('tol.{tbl}','{col}'), (SELECT MAX({col}) FROM tol.{tbl}));")
w("COMMIT;")
open('/home/claude/tol/sql/02_seed.sql', 'w').write("\n".join(out) + "\n")
print(len(lap), 'laporan', len(pen), 'penanganan', len(kend), 'kendaraan', len(foto), 'foto', len(riw), 'riwayat', len(appr), 'approval')
