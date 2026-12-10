# Keputusan Arsitektur dan Trade-off

Dokumen ini menjelaskan alasan pemilihan setiap komponen, alternatif yang dipertimbangkan, dan konsekuensinya. Konteksnya: API inventaris skala kecil (satu entity, beban rendah) untuk tugas individu, di AWS Academy Sandbox yang punya batasan IAM, KMS, dan jenis instance.

## Kebutuhan

| Kebutuhan | Turunan desain |
| --- | --- |
| REST API CRUD untuk data inventaris | Server aplikasi Node.js + Express |
| Data harus tetap ada walau server aplikasi mati atau diganti | Database terpisah dari server aplikasi (RDS) |
| Database tidak boleh bisa diakses dari internet | RDS di subnet private, SG berbasis referensi SG |
| Kredensial tidak boleh ada di kode atau dokumen | Password hanya di server, file root-only, di luar Git |
| Sistem harus pulih sendiri dari gangguan umum | systemd `Restart=always`, aplikasi tahan DB down |
| Biaya serendah mungkin | Instance burstable terkecil, tanpa NAT gateway, Single-AZ |

## Keputusan

### 1. Compute: EC2 (bukan Elastic Beanstalk, Lambda, atau ECS)

- **Dipilih:** satu instance EC2 t3.micro dengan Amazon Linux 2023.
- **Alasan:**
  - Track A tugas ini memang Cloud VM.
  - EC2 memberi kontrol penuh dan memperlihatkan konsep dasar: VPC, subnet, SG, IAM instance profile.
  - Aplikasi Express bisa dipindah apa adanya tanpa diubah.
- **Alternatif:**
  - **Elastic Beanstalk:** lebih sedikit pekerjaan manual, tapi menyembunyikan detail jaringan yang justru ingin ditunjukkan, dan butuh role yang belum tentu ada di sandbox.
  - **Lambda + API Gateway:** murah untuk beban rendah, tapi koneksi Lambda ke RDS di VPC perlu RDS Proxy atau manajemen koneksi khusus, dan cold start.
  - **ECS Fargate:** cocok untuk container, tapi menambah kerumitan (image, registry, task definition) yang tidak sebanding untuk satu service kecil.
- **Konsekuensi:** OS, patch, dan proses aplikasi dikelola sendiri. Hal ini diatasi dengan user data (`dnf update`) dan systemd.

### 2. Database: RDS MySQL (bukan MySQL di EC2 atau DynamoDB)

- **Dipilih:** RDS MySQL 8.4, db.t4g.micro, 20 GiB gp2, Single-AZ.
- **Alasan:**
  - Data relasional sederhana dengan skema tetap.
  - RDS menangani backup otomatis, patch engine, dan endpoint DNS yang stabil.
  - Data terpisah dari server aplikasi, jadi EC2 bisa di-reboot atau diganti tanpa kehilangan data. Ini dibuktikan di uji P2.
- **Alternatif:**
  - **MySQL di EC2 yang sama:** lebih murah, tapi data ikut hilang kalau instance rusak, dan backup harus diurus sendiri.
  - **DynamoDB:** serverless dan tanpa server untuk dikelola, tapi model key-value kurang cocok dengan materi Track A (RDS), dan query butuh desain ulang.
- **Konsekuensi:** Single-AZ berarti ada downtime saat RDS reboot atau AZ bermasalah (dibuktikan di uji R3: API membalas 503 lalu pulih). Multi-AZ menghilangkan ini, tapi biayanya dua kali lipat.

### 3. Jaringan: public subnet untuk EC2, private subnet untuk RDS, tanpa NAT gateway

- **Dipilih:**
  - VPC 10.0.0.0/16 dengan 2 AZ.
  - EC2 di public subnet dengan IP publik.
  - RDS di DB subnet group dari 2 subnet private.
- **Alasan:**
  - RDS mewajibkan subnet group di minimal 2 AZ.
  - Subnet private tidak punya route ke internet, jadi RDS tidak bisa dijangkau dari luar walaupun SG salah konfigurasi (defense in depth).
  - RDS tidak butuh akses keluar, jadi NAT gateway tidak diperlukan. NAT gateway adalah komponen termahal (sekitar USD 33 per bulan) dan dihapus.
- **Alternatif:** EC2 di private subnet di belakang Application Load Balancer (ALB). Ini lebih aman dan bisa HTTPS, tapi butuh ALB (sekitar USD 16 per bulan) dan NAT gateway atau VPC endpoint supaya EC2 bisa update paket dan konek ke Session Manager.
- **Konsekuensi:** EC2 langsung terekspos di port 3000. Mitigasinya: SG hanya membuka 3000, tanpa port 22, dan aplikasi melakukan validasi input.

### 4. Security group berbasis referensi

- `inventory-ec2-sg`: inbound hanya TCP 3000.
- `inventory-rds-sg`: inbound TCP 3306 dengan source berupa **SG** `inventory-ec2-sg`, bukan CIDR.
- **Alasan:** aturan mengikuti identitas resource, bukan IP. Kalau EC2 diganti atau IP-nya berubah, aturan tetap benar, dan tidak ada resource lain di VPC yang bisa ke database.

### 5. Akses admin: Session Manager (bukan SSH)

- **Dipilih:** EC2 tanpa key pair, port 22 tidak dibuka sama sekali, akses shell lewat AWS Systems Manager Session Manager dengan `LabInstanceProfile`.
- **Alasan:**
  - Tidak ada port admin yang terbuka ke internet.
  - Tidak ada private key yang bisa bocor.
  - Akses dikendalikan IAM.
- **Trade-off:** butuh SSM agent (sudah ada di Amazon Linux 2023), instance profile dengan izin SSM, dan akses keluar HTTPS. Di Week 12, SSH masih dibuka sebagai cadangan. Di versi akhir, SSH ditutup penuh.

### 6. Pengelolaan rahasia: file environment root-only (bukan Secrets Manager)

- **Dipilih:**
  - Password RDS di-generate otomatis oleh AWS dan dimasukkan sekali saat setup.
  - Password disimpan di `/etc/inventory-api/inventory-api.env` (pemilik root, `chmod 600`) dan dibaca systemd sebelum menurunkan hak ke user aplikasi.
  - Tidak pernah ada di Git, dokumen, atau command line.
- **Alternatif:** AWS Secrets Manager atau SSM Parameter Store SecureString dengan rotasi otomatis. Ini pilihan ideal untuk produksi, tapi akses Secrets Manager ditolak di sandbox, dan KMS juga tidak tersedia (enkripsi KMS untuk RDS saja ditolak).
- **Saat deploy dengan `aws-provision.sh`:** password dikirim ke EC2 sebagai parameter SSM Run Command. Password tidak muncul di Git atau di output skrip, tapi tercatat di riwayat Run Command akun lab. Ini diterima karena akunnya sementara dan dihapus setelah pengujian.
- **Konsekuensi:** rotasi password manual. Siapa pun yang punya root di EC2 bisa membaca password. Mitigasinya: root hanya bisa dicapai lewat Session Manager yang dikendalikan IAM.

### 7. Enkripsi: in-transit wajib, at-rest tidak tersedia

- Enkripsi at rest RDS memerlukan KMS, yang tidak bisa dipakai di sandbox.
- **Rencana kompensasi:** parameter group dengan `require_secure_transport = 1`, sehingga RDS menolak koneksi tanpa TLS.
- **As-built:** sandbox menolak perubahan parameter group, jadi RDS memakai parameter group default (`require_secure_transport = 0`). TLS dipaksa dari sisi aplikasi: `mysql2` selalu memakai TLS dan memverifikasi sertifikat server dengan CA bundle resmi RDS (`rejectUnauthorized: true`). Uji S2 mencatat TLSv1.3 dengan `TLS_AES_256_GCM_SHA384`.
- **Risiko yang tersisa:** klien lain yang tidak memakai TLS masih diterima server. Risikonya kecil karena port 3306 hanya terbuka untuk `inventory-ec2-sg`.
- **Trade-off:** sedikit overhead handshake TLS, tidak signifikan untuk pool 5 koneksi.

### 8. Ketahanan proses: systemd

- **Dipilih:** service systemd dengan:
  - `Restart=always` dan `RestartSec=3`
  - `StartLimitIntervalSec=0`, supaya tidak berhenti mencoba saat RDS belum siap
  - aktif saat boot
- **Alasan:** cara bawaan Linux tanpa dependensi tambahan. Proses yang crash hidup lagi dalam beberapa detik (uji R1), dan aplikasi naik sendiri setelah reboot (uji R2).
- **Alternatif:** pm2. Fungsinya mirip, tapi menambah dependensi global dan tidak ada fitur sandboxing seperti `ProtectSystem` dan `NoNewPrivileges`.
- Aplikasi berjalan sebagai user sistem `inventory` tanpa shell, dengan kode read-only milik root (least privilege).

### 9. Ketahanan aplikasi

- Pool koneksi `mysql2` membuat koneksi baru setelah database kembali. Saat database down, API membalas 503/500 tanpa crash, lalu pulih sendiri (uji R3).
- Semua error internal hanya dicatat di log server (journald). Klien hanya menerima pesan generik, jadi tidak ada kebocoran IP privat, nama user DB, atau stack trace.
- Validasi input di semua endpoint, dan query memakai parameter (`?`) sehingga aman dari SQL injection.

### 10. Ukuran instance dan storage

- **t3.micro dan db.t4g.micro:** kelas burstable terkecil yang diizinkan sandbox, cukup untuk beban tugas.
- **gp2 (bukan gp3):** gp3 tidak tersedia di sandbox. Untuk volume kecil, performanya setara.

## Pemetaan ke AWS Well-Architected

| Pilar | Penerapan |
| --- | --- |
| Operational excellence | Setup satu skrip yang idempoten, log terpusat di journald, uji otomatis di GitHub Actions, panduan deploy dan cleanup tertulis |
| Security | Subnet private untuk DB, SG berbasis referensi, tanpa port 22, Session Manager, TLS dengan verifikasi sertifikat, user non-root, rahasia di luar Git, validasi input, header keamanan |
| Reliability | systemd auto-restart dan auto-start, data di RDS terpisah dari compute, backup otomatis RDS, aplikasi tahan DB down |
| Performance efficiency | Pool koneksi, instance burstable sesuai beban |
| Cost optimization | Tanpa NAT gateway, Single-AZ, instance terkecil, autoscaling storage mati, cleanup setelah pengujian |
| Sustainability | Instance Graviton (t4g) untuk database, resource hanya hidup selama dipakai |

## Batasan dan pengembangan berikutnya

| Batasan sekarang | Langkah berikutnya |
| --- | --- |
| HTTP tanpa TLS di sisi klien, port 3000 langsung | ALB dengan sertifikat ACM (HTTPS), EC2 pindah ke private subnet |
| Satu instance EC2 (single point of failure) | Auto Scaling Group minimal 2 instance di 2 AZ di belakang ALB |
| RDS Single-AZ | Multi-AZ untuk failover otomatis |
| Password di file server, rotasi manual | Secrets Manager dengan rotasi otomatis |
| Tanpa enkripsi at rest | Aktifkan enkripsi KMS di akun non-sandbox |
| TLS belum dipaksa di sisi server | Parameter group dengan `require_secure_transport = 1` |
| API tanpa autentikasi | API key atau JWT, plus rate limiting |
| Node.js 18 dari repo default Amazon Linux 2023 | Pindah ke paket `nodejs22` (sudah diuji di CI) |
| Monitoring manual | CloudWatch Agent untuk log, alarm CPU dan status check |
