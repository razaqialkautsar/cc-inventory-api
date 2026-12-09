# Naskah Video Demo (target 4 menit 30 detik)

Batas video 3 sampai 5 menit. Rekam setelah semua resource berjalan dan sebelum cleanup. Siapkan tab browser dan terminal terlebih dahulu supaya tidak ada waktu terbuang:

- Tab 1: diagram `docs/architecture.png`
- Tab 2: AWS Console VPC (resource map)
- Tab 3: EC2 → Security Groups
- Tab 4: RDS → `inventory-db`
- Tab 5: EC2 → `inventory-api-server`
- Tab 6: `http://<public-ip>:3000/health`
- Terminal Git Bash di root repo
- Session Manager sudah terbuka di tab lain

Narasi boleh diubah sesuai gaya bicara sendiri. Kunci tiap bagian ada di kolom "Poin wajib".

| Waktu | Tampilan | Poin wajib |
| --- | --- | --- |
| 0:00 sampai 0:20 | Wajah atau slide judul | Nama, NIU, judul proyek, Track A EC2 + RDS |
| 0:20 sampai 1:05 | Diagram arsitektur | Alur request, pemisahan subnet, alasan desain |
| 1:05 sampai 2:05 | AWS Console | VPC, SG, RDS, EC2 as-built |
| 2:05 sampai 3:05 | Browser dan terminal | Aplikasi berfungsi: CRUD dan uji otomatis |
| 3:05 sampai 4:05 | Session Manager dan terminal | Persistensi, keamanan, recovery |
| 4:05 sampai 4:30 | Diagram atau README | Trade-off, cleanup, penutup |

## 0:00 Pembuka

> Halo, saya [nama], NIU [NIU]. Ini demo proyek Cloud Computing Track A: Inventory API, REST API untuk mencatat inventaris barang, di-deploy di AWS memakai EC2 dan RDS MySQL.

## 0:20 Arsitektur

Tunjuk komponen di diagram sambil bicara.

> Request dari user masuk lewat internet gateway ke EC2 di subnet public, port 3000. Di EC2 berjalan Node.js Express sebagai service systemd. Datanya disimpan di RDS MySQL 8.4 yang ada di subnet private. RDS tidak punya akses publik, tidak ada NAT gateway, dan security group-nya hanya menerima port 3306 dari security group EC2. Koneksi aplikasi ke database wajib TLS.
>
> Saya memisahkan aplikasi dan database supaya data tetap aman walaupun server aplikasi mati atau diganti. Untuk admin saya pakai Session Manager, jadi port SSH sama sekali tidak dibuka.

## 1:05 Walkthrough AWS Console

Klik cepat, masing-masing sekitar 10 detik:

1. **VPC resource map:** "VPC dengan 2 AZ, 2 subnet public, 2 subnet private, tanpa NAT gateway."
2. **SG `inventory-ec2-sg`:** "Inbound hanya port 3000, tidak ada port 22."
3. **SG `inventory-rds-sg`:** "Port 3306, source-nya security group EC2, bukan alamat IP."
4. **RDS `inventory-db`, tab Connectivity:** "MySQL 8.4, db.t4g.micro, Publicly accessible No, di DB subnet group private."
5. **RDS tab Configuration, parameter group:** "`require_secure_transport` bernilai 1, jadi koneksi tanpa TLS ditolak. Ini pengganti enkripsi at rest yang tidak bisa dipakai karena sandbox tidak memberi akses KMS."
6. **EC2 `inventory-api-server`:** "t3.micro, tanpa key pair, IAM role LabInstanceProfile untuk Session Manager."

## 2:05 Aplikasi berfungsi

1. Browser: buka `/health`. "Health check menunjukkan aplikasi terhubung ke database."
2. Terminal laptop: `bash scripts/test-api.sh http://<public-ip>:3000`
   > Skrip ini menguji semua endpoint: create, read, update, delete, plus validasi input. Misalnya quantity negatif ditolak 400, JSON rusak ditolak tanpa stack trace, dan percobaan SQL injection di parameter id ditolak.
3. Scroll ke ringkasan: "20 PASS, 0 FAIL."
4. Browser: buka `/items`.

## 3:05 Persistensi, keamanan, recovery

1. **Recovery (Session Manager):** `sudo bash /opt/inventory-api/scripts/test-recovery.sh crash`
   > Saya matikan paksa proses Node. systemd langsung menyalakannya lagi, pulih dalam beberapa detik dengan PID baru.
2. **Persistensi:** `sudo bash /opt/inventory-api/scripts/db-query.sh items`
   > Data yang dibuat lewat API benar-benar tersimpan di RDS. Saya juga sudah menguji reboot EC2 dan reboot RDS, dan datanya tetap ada. Buktinya ada di folder evidence.
3. **Keamanan (laptop):** tampilkan hasil `bash scripts/test-security.sh ...` yang sudah dijalankan sebelumnya (scroll cepat).
   > Dari internet, endpoint RDS hanya resolve ke IP privat, port 3306 dan 22 tertutup, error tidak membocorkan detail, dan tidak ada kredensial di repo maupun riwayat Git.
4. Sebut skenario reboot RDS:
   > Saat RDS di-reboot, health check berubah ke 503 tanpa aplikasi crash, lalu kembali 200 sendiri begitu database hidup.

## 4:05 Trade-off dan penutup

> Trade-off utamanya: saya pakai Single-AZ dan satu EC2 tanpa load balancer untuk menekan biaya, sekitar 26 dolar per bulan kalau jalan terus. Konsekuensinya ada downtime singkat saat database reboot. Untuk produksi, langkah berikutnya adalah ALB dengan HTTPS, Auto Scaling di 2 AZ, RDS Multi-AZ, dan Secrets Manager. Setelah rekaman ini, semua resource saya hapus sesuai langkah cleanup di README. Terima kasih.

## Checklist sebelum upload

- [ ] Durasi 3 sampai 5 menit
- [ ] Tidak ada password, endpoint lengkap dengan kredensial, atau token yang terlihat di layar (password RDS jangan pernah ditampilkan)
- [ ] Suara jelas, teks di layar terbaca (zoom browser 125% kalau perlu)
- [ ] Link video diatur bisa dilihat siapa saja yang punya link
