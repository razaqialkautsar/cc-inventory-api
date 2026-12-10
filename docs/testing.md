# Rencana dan Hasil Pengujian

Pengujian mencakup empat kategori: fungsional, persistensi data, keamanan, dan kegagalan/pemulihan (failure/recovery). Semua skrip ada di folder [`scripts/`](../scripts) dan mencetak hasil `[PASS]`/`[FAIL]`, jadi output-nya bisa langsung dipakai sebagai bukti.

Bukti disimpan di [`docs/evidence/week14/`](evidence/week14), dan nomor bukti di tabel merujuk ke nama file di sana. Log teks disimpan di `docs/evidence/week14/logs/`.

## Skrip pengujian

| Skrip | Dijalankan di | Fungsi |
| --- | --- | --- |
| `scripts/test-api.sh [URL]` | Laptop atau EC2 | 20 cek: health, CRUD lengkap, validasi input, SQL injection, error handling |
| `scripts/test-persistence.sh create\|verify\|cleanup [URL]` | Laptop | Buat item penanda, lakukan gangguan, cek item masih utuh |
| `scripts/test-security.sh <URL> <RDS_ENDPOINT>` | Laptop (luar AWS) | 15 cek: port, DNS RDS, header, kebocoran error, kredensial di Git |
| `scripts/test-recovery.sh crash\|watch\|boot` | EC2 (`crash`, `boot`), laptop (`watch`) | Simulasi crash, pantau down dan pulih, cek service setelah reboot |
| `scripts/db-query.sh items\|tls` | EC2 | Lihat isi tabel langsung di RDS, cek TLS |

Di laptop, jalankan dari root repo memakai Git Bash. Di EC2, skrip ada di `/opt/inventory-api/scripts/`. Di bawah ini `URL` = `http://<public-ip>:3000`.

## Matriks uji

| ID | Kategori | Skenario | Hasil yang diharapkan | Bukti | Hasil AWS (9 Des 2026) |
| --- | --- | --- | --- | --- | --- |
| F1 | Fungsional | `test-api.sh` dari laptop ke IP publik | 20/20 PASS | `logs/12-test-api.log` | **PASS**, 20/20 |
| F2 | Fungsional | `GET /health` dan `GET /items` dari browser | 200, db connected | `10-browser-health.jpg`, `11-browser-items.jpg` | **PASS** |
| P1 | Persistensi | Restart service aplikasi | Item penanda masih ada | `logs/13-persistence-restart.log` | **PASS**, item id 2 utuh |
| P2 | Persistensi | Reboot EC2 | Item penanda masih ada | `logs/14-ec2-reboot.log` | **PASS** |
| P3 | Persistensi | Reboot RDS | Item penanda masih ada | `logs/19-rds-reboot-action.log` | **PASS** |
| P4 | Persistensi | Query langsung ke tabel di RDS | Data dari API ada di RDS | `logs/15-db-query-items.log` | **PASS** |
| S1 | Keamanan | `test-security.sh` dari laptop | 15/15 PASS | `logs/16-test-security.log` | **PASS**, 15/15 |
| S2 | Keamanan | Koneksi aplikasi ke RDS memakai TLS | TLS aktif dengan verifikasi sertifikat | `logs/17-db-tls.log`, `logs/09-service-hardening.log` | **PASS sebagian**: TLSv1.3 `TLS_AES_256_GCM_SHA384`, sertifikat diverifikasi. Server belum menolak plaintext (`require_secure_transport = 0`, lihat catatan) |
| S3 | Keamanan | Konfigurasi SG, RDS, EC2, service | Sesuai desain least privilege | `02` sampai `07b` (jpg), `logs/03-04`, `05`, `06`, `07`, `09` | **PASS** |
| R1 | Recovery | Proses Node di-kill paksa | systemd menyalakan ulang dalam beberapa detik | `logs/18-recovery-crash.log` | **PASS**, pulih 4 detik |
| R2 | Recovery | Reboot EC2 | Service hidup otomatis setelah boot | `logs/14-ec2-reboot.log`, `logs/14-ec2-reboot-watch.log` | **PASS**, API tidak menjawab sekitar 25 detik, lalu 200 tanpa campur tangan |
| R3 | Recovery | Reboot RDS (database down) | API membalas 503 tanpa crash, lalu pulih sendiri | `logs/19-rds-reboot-watch.log`, `logs/20-rds-events.log` | **PASS**, 503 sekitar 14 detik, pulih tanpa restart aplikasi |
| R4 | Recovery | Akses jaringan EC2 ke RDS diputus (rule SG dihapus) | Service gagal start dan terus dicoba, pulih saat rule dikembalikan | `logs/21-sg-failure-recovery.log` | **PASS**, `ETIMEDOUT` dan restart berulang, 200 lagi 6 detik setelah rule dikembalikan |
| C1 | Otomatis | GitHub Actions (Node 18 dan 22, MySQL 8.4) | Semua job hijau | tab Actions di GitHub | **PASS** |

Nama file di kolom Bukti relatif terhadap `docs/evidence/week14/`.

### Catatan hasil

- **S2:** sandbox menolak perubahan DB parameter group, jadi RDS memakai parameter group default dan `require_secure_transport` tetap 0. Aplikasi tetap selalu konek lewat TLS 1.3 dengan verifikasi sertifikat CA RDS (`rejectUnauthorized: true`), dan port 3306 hanya bisa dicapai dari `inventory-ec2-sg`. Yang belum terpenuhi adalah penolakan di sisi server untuk klien yang tidak memakai TLS. Di akun non-sandbox, cukup pasang parameter group dengan `require_secure_transport = 1`.
- **R2:** reboot dilakukan dengan `aws ec2 reboot-instances`, sehingga IP publik tidak berubah.
- **R3, R4:** reboot RDS dan perubahan rule SG dijalankan lewat AWS CLI (`aws rds reboot-db-instance`, `aws ec2 revoke/authorize-security-group-ingress`), bukan Console. Efeknya sama.

## Langkah pengujian

### F1, F2: Fungsional

```bash
bash scripts/test-api.sh http://<public-ip>:3000 | tee docs/evidence/week14/logs/12-test-api.log
```

Buka juga `http://<public-ip>:3000/health` dan `http://<public-ip>:3000/items` di browser.

### P1: Data tetap ada setelah restart aplikasi

```bash
# laptop
bash scripts/test-persistence.sh create http://<public-ip>:3000
# EC2 (Session Manager)
sudo systemctl restart inventory-api
# laptop
bash scripts/test-persistence.sh verify http://<public-ip>:3000
```

### P2, R2: Reboot EC2

1. Laptop: `bash scripts/test-recovery.sh watch http://<public-ip>:3000 300`, biarkan berjalan.
2. Console: EC2 → instance → Instance state → **Reboot**. Reboot tidak mengubah IP publik. Jangan pakai stop/start, karena IP publik akan berganti.
3. Setelah `watch` menunjukkan 200 lagi, Session Manager: `sudo bash /opt/inventory-api/scripts/test-recovery.sh boot`.
4. Laptop: `bash scripts/test-persistence.sh verify http://<public-ip>:3000`.

### P4: Data benar-benar tersimpan di RDS

```bash
sudo bash /opt/inventory-api/scripts/db-query.sh items
```

### S1: Uji keamanan dari luar AWS

```bash
bash scripts/test-security.sh http://<public-ip>:3000 <endpoint-rds> | tee docs/evidence/week14/logs/16-test-security.log
```

Yang dibuktikan:

- Endpoint RDS hanya resolve ke IP privat
- Port 3306 dan 22 tertutup dari internet
- Header keamanan terpasang
- Error tidak membocorkan detail
- Tidak ada kredensial di repo maupun riwayat Git

### S2: TLS ke RDS

```bash
sudo bash /opt/inventory-api/scripts/db-query.sh tls
```

Diharapkan:

- `Ssl_version` dan `Ssl_cipher` terisi
- Kalau parameter group bisa diubah: `require_secure_transport = 1` dan koneksi `--skip-ssl` ditolak. Di sandbox nilainya tetap 0 (lihat catatan hasil S2)

Log service juga menunjukkan `koneksi DB TLS`.

### S3: Konfigurasi

Screenshot:

- Inbound rule kedua SG
- RDS (Public access No, subnet group private)
- EC2 (tanpa key pair, IAM role)

Lalu di EC2:

```bash
systemctl status inventory-api --no-pager | head -n 5
ps -o user,pid,cmd -C node
sudo ls -l /etc/inventory-api/
```

Diharapkan:

- Proses `node` berjalan sebagai user `inventory`
- File env bermode `-rw-------` milik root

### R1: Aplikasi crash

```bash
sudo bash /opt/inventory-api/scripts/test-recovery.sh crash
```

### R3, P3: Database down (reboot RDS)

1. Laptop: `bash scripts/test-persistence.sh create http://<public-ip>:3000`
2. Laptop: `bash scripts/test-recovery.sh watch http://<public-ip>:3000 600 | tee docs/evidence/week14/logs/19-rds-reboot-watch.log`
3. Console: RDS → `inventory-db` → Actions → **Reboot** (tanpa failover).
4. Amati `/health` berubah 200 → 503 → 200 tanpa restart aplikasi.
5. Laptop: `bash scripts/test-persistence.sh verify http://<public-ip>:3000`
6. Screenshot RDS → `inventory-db` → tab **Logs & events** → Recent events (DB instance restarted).

### R4: Jaringan ke database terputus

1. Console: `inventory-rds-sg` → Edit inbound rules → hapus rule 3306 → Save.
2. EC2: `sudo systemctl restart inventory-api`, lalu `sudo journalctl -u inventory-api -f`. Restart memaksa koneksi baru, jadi pemutusan langsung terasa.
3. Log menunjukkan `Gagal konek ke database` dan systemd mencoba start ulang terus.
4. Kembalikan rule 3306 dari `inventory-ec2-sg`.
5. Dalam beberapa detik service berhasil start, `/health` kembali 200.

### C1: GitHub Actions

Workflow [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) berjalan otomatis setiap push ke `main`. Workflow ini menjalankan MySQL 8.4, lalu menjalankan `test-api.sh` dan uji persistensi (restart API) di Node 18 dan 22. Lihat tab **Actions** di GitHub.

## Uji pra-deploy (lokal)

Sebelum deploy ke AWS, aplikasi diuji di laptop dengan MySQL 8.4 lokal (Node 24) pada 9 Des 2026:

| Uji | Hasil |
| --- | --- |
| `test-api.sh` | 20 PASS, 0 FAIL |
| Persistensi: buat item, kill proses API, start ulang, cek item | PASS |
| Database dimatikan saat API jalan | `/health` 503 `{"status":"error","db":"disconnected"}`, CRUD 500 `{"message":"terjadi kesalahan di server"}`, API tidak crash. Detail `ECONNREFUSED` hanya di log server |
| Database dinyalakan lagi | `/health` kembali 200 tanpa restart API (pool membuat koneksi baru) |
| `test-security.sh` bagian header, kebocoran error, kredensial Git | Semua PASS. Cek port/DNS hanya bermakna di AWS |
