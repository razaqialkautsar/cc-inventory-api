# cc-inventory-api

![CI](https://github.com/razaqialkautsar/cc-inventory-api/actions/workflows/ci.yml/badge.svg)

REST API inventaris barang yang di-deploy di AWS dengan **EC2 + RDS MySQL** (Cloud Computing, Track A: Cloud VM). Repo ini berisi kode, konfigurasi deployment, skrip pengujian, dan dokumentasi as-built.

## Use case

Mencatat inventaris barang (misalnya inventaris lab): nama barang, kategori, jumlah stok, dan lokasi penyimpanan.

## Arsitektur (as-built)

![Arsitektur](docs/architecture.png)

Sumber diagram: [docs/inventory-architecture.drawio](docs/inventory-architecture.drawio).

```
User (browser / curl)                     Developer
   │ HTTP :3000                              │ Session Manager (HTTPS, IAM LabRole)
   ▼                                         │ tanpa SSH, tanpa key pair
Internet Gateway                             │
   │                                         │
┌──┴─────────────────── VPC inventory-vpc (10.0.0.0/16), tanpa NAT ─────────┴──┐
│  Public subnet us-east-1a               Private subnets us-east-1a + 1b      │
│  ┌─────────────────────────────┐        ┌───────────────────────────────┐    │
│  │ EC2 inventory-api-server    │ MySQL  │ RDS MySQL inventory-db        │    │
│  │ Node.js + Express :3000     │ :3306  │ MySQL 8.4 · db.t4g.micro      │    │
│  │ systemd, user non-root      │ TLS ──►│ database inventorydb          │    │
│  │ SG: inventory-ec2-sg        │        │ SG: inventory-rds-sg          │    │
│  │ IAM: LabInstanceProfile     │        │ Public access: No             │    │
│  └─────────────────────────────┘        └───────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────────────────┘
```

Alasan desain dan trade-off: [docs/architecture-decisions.md](docs/architecture-decisions.md).

## Layanan AWS yang digunakan

| Layanan | Resource | Konfigurasi | Fungsi |
| --- | --- | --- | --- |
| Amazon VPC | `inventory-vpc` | 10.0.0.0/16, 2 AZ, 2 subnet public + 2 private, internet gateway, tanpa NAT gateway | Isolasi jaringan |
| Amazon EC2 | `inventory-api-server` | t3.micro, Amazon Linux 2023, EBS gp2 8 GiB, subnet public, tanpa key pair | Server aplikasi |
| Amazon RDS for MySQL | `inventory-db` | MySQL 8.4, db.t4g.micro, 20 GiB gp2, Single-AZ, Public access No, backup otomatis 1 hari | Database |
| RDS DB subnet group | `inventory-db-subnet-group` | 2 subnet private (1a, 1b) | Penempatan RDS di subnet private |
| RDS parameter group | `inventory-mysql84-tls` | `require_secure_transport = 1` | Wajib TLS |
| Security group | `inventory-ec2-sg` | Inbound TCP 3000 dari 0.0.0.0/0 (tanpa port 22) | Firewall EC2 |
| Security group | `inventory-rds-sg` | Inbound TCP 3306 hanya dari `inventory-ec2-sg` | Firewall RDS |
| IAM | `LabInstanceProfile` (role `LabRole`) | Bawaan AWS Academy | Izin Session Manager untuk EC2 |
| AWS Systems Manager | Session Manager | Akses shell lewat browser | Admin tanpa SSH |

Lingkungan: AWS Academy Cloud Foundations Sandbox, region us-east-1.

## Endpoint API

Base URL: `http://<public-ip-ec2>:3000`

| Operasi | Method | Path | Sukses | Error |
| --- | --- | --- | --- | --- |
| Health check (cek koneksi DB) | GET | `/health` | 200 | 503 kalau DB tidak terhubung |
| Buat item | POST | `/items` | 201 | 400 validasi |
| Daftar semua item | GET | `/items` | 200 | |
| Ambil satu item | GET | `/items/:id` | 200 | 400 id tidak valid, 404 |
| Ubah item (parsial) | PUT | `/items/:id` | 200 | 400, 404 |
| Hapus item | DELETE | `/items/:id` | 200 | 400, 404 |

Contoh:

```bash
curl -X POST http://<ip>:3000/items -H 'Content-Type: application/json' \
  -d '{"name":"Arduino Uno","category":"elektronik","quantity":10,"location":"Lab 1"}'
# 201 {"id":1,"name":"Arduino Uno","category":"elektronik","quantity":10,"location":"Lab 1","created_at":"..."}

curl -X PUT http://<ip>:3000/items/1 -H 'Content-Type: application/json' -d '{"quantity":7}'
# 200 {"id":1,...,"quantity":7,...}
```

Aturan validasi:

- `name` wajib, teks, maksimal 100 karakter
- `category` maksimal 50 karakter, `location` maksimal 100 karakter
- `quantity` bilangan bulat 0 sampai 1.000.000
- `id` bilangan bulat positif

Error selalu dibalas JSON `{"message": "..."}` tanpa detail internal.

### Entity `items`

| Kolom | Tipe |
| --- | --- |
| id | INT, PK, auto increment |
| name | VARCHAR(100), wajib |
| category | VARCHAR(50) |
| quantity | INT, default 0 |
| location | VARCHAR(100) |
| created_at | TIMESTAMP |

Tabel dibuat otomatis saat aplikasi start. Skema lengkap: [schema.sql](schema.sql).

## Struktur repo

```
app.js                        Aplikasi Express
package.json, package-lock.json  Dependensi (express, mysql2, dotenv)
schema.sql                    Skema database
.env.example                  Contoh konfigurasi untuk development lokal
deploy/inventory-api.service  Unit systemd (auto-restart, hardening)
scripts/setup-ec2.sh          Setup otomatis di EC2
scripts/test-*.sh             Skrip pengujian
scripts/db-query.sh           Query langsung ke RDS dari EC2
.github/workflows/ci.yml      Uji otomatis di GitHub Actions
docs/                         Diagram, panduan deploy, pengujian, keputusan arsitektur, bukti
```

## Deployment

Panduan lengkap langkah demi langkah: **[docs/deployment-guide.md](docs/deployment-guide.md)**. Ringkasannya:

1. **VPC** `inventory-vpc` dengan wizard "VPC and more": 2 AZ, 2 subnet public, 2 private, NAT gateway None.
2. **Security group** `inventory-ec2-sg` (inbound 3000) dan `inventory-rds-sg` (inbound 3306 dari `inventory-ec2-sg`).
3. **DB subnet group** `inventory-db-subnet-group` berisi 2 subnet private.
4. **Parameter group** `inventory-mysql84-tls` (family mysql8.4), set `require_secure_transport = 1`.
5. **RDS** `inventory-db`:
   - MySQL 8.4, db.t4g.micro, 20 GiB gp2, Single-AZ, Public access No
   - Initial DB `inventorydb`, password auto-generate
   - Parameter group di atas, tanpa enkripsi
6. **EC2** `inventory-api-server`:
   - t3.micro, Amazon Linux 2023, 8 GiB gp2, tanpa key pair
   - Subnet public1, auto-assign public IP, `LabInstanceProfile`
   - User data: `dnf update -y && dnf install -y nodejs git mariadb105`
7. **Connect lewat Session Manager**, lalu:
   ```bash
   curl -fsSL https://raw.githubusercontent.com/razaqialkautsar/cc-inventory-api/main/scripts/setup-ec2.sh -o /tmp/setup-ec2.sh
   sudo bash /tmp/setup-ec2.sh   # minta endpoint RDS dan password (tidak ditampilkan)
   ```
   Skrip memasang aplikasi di `/opt/inventory-api`, membuat user sistem `inventory`, menyimpan konfigurasi di `/etc/inventory-api/inventory-api.env` (root, `chmod 600`), mengunduh CA bundle RDS untuk TLS, lalu menyalakan service systemd `inventory-api`.
8. **Verifikasi:** `http://<public-ip>:3000/health`, lalu `bash scripts/test-api.sh http://<public-ip>:3000` dari laptop.

## Cleanup

Lakukan setelah bukti dan video selesai. Urutan ini menghindari error dependensi:

1. EC2 → Terminate `inventory-api-server`.
2. RDS → Delete `inventory-db` (tanpa final snapshot, tanpa retain automated backups). Tunggu sampai terhapus.
3. RDS → hapus subnet group `inventory-db-subnet-group` dan parameter group `inventory-mysql84-tls`.
4. EC2 → Security Groups → hapus `inventory-rds-sg`, lalu `inventory-ec2-sg`.
5. VPC → Delete `inventory-vpc` (subnet, route table, internet gateway ikut terhapus).
6. Cek ulang EC2 (instances, volumes, Elastic IP), RDS (databases, snapshots), dan VPC kosong, lalu End lab.

Detail dan perkiraan biaya: [docs/deployment-guide.md#9-cleanup](docs/deployment-guide.md#9-cleanup).

## Pengujian

Rencana, langkah, dan hasil lengkap: **[docs/testing.md](docs/testing.md)**. Bukti: **[docs/evidence/](docs/evidence/README.md)**.

| Kategori | Cara uji | Skrip |
| --- | --- | --- |
| Fungsional | 20 cek CRUD, validasi, SQL injection, error handling | `scripts/test-api.sh` |
| Persistensi | Data tetap ada setelah restart aplikasi, reboot EC2, reboot RDS | `scripts/test-persistence.sh` |
| Keamanan | Port dan DNS dari internet, header, kebocoran error, kredensial di Git, TLS ke RDS | `scripts/test-security.sh`, `scripts/db-query.sh tls` |
| Failure/recovery | Proses crash, reboot EC2, reboot RDS, akses jaringan ke DB diputus | `scripts/test-recovery.sh` |
| Otomatis | Node 18 dan 22 dengan MySQL 8.4 di setiap push | GitHub Actions |

## Keamanan

- **Jaringan:**
  - RDS di subnet private tanpa route ke internet, Public access No, tanpa NAT gateway.
  - Port 3306 hanya terbuka untuk security group EC2.
  - EC2 hanya membuka port 3000. Tidak ada port 22, akses admin lewat Session Manager, dan instance tanpa key pair.
- **Enkripsi:** koneksi aplikasi ke RDS wajib TLS (`require_secure_transport = 1`) dengan verifikasi sertifikat CA RDS. Ini pengganti enkripsi at rest yang tidak tersedia di sandbox.
- **Kredensial:**
  - Password RDS di-generate AWS dan hanya disimpan di `/etc/inventory-api/inventory-api.env` (root, `chmod 600`).
  - Tidak ada di kode, dokumen, atau riwayat Git. `.env` dan `*.pem` ada di `.gitignore`.
- **Proses:** aplikasi berjalan sebagai user sistem `inventory` tanpa shell, kode read-only, dengan sandbox systemd (`NoNewPrivileges`, `ProtectSystem=strict`, `ProtectHome`, dll.).
- **Aplikasi:**
  - Validasi input di semua endpoint dan query berparameter (aman dari SQL injection).
  - Error internal hanya dicatat di log server, klien menerima pesan generik.
  - Batas ukuran body 10 KB, header keamanan (`X-Content-Type-Options`, `X-Frame-Options`, `Content-Security-Policy`), tanpa `X-Powered-By`.
- **IAM:** memakai `LabRole` / `LabInstanceProfile` bawaan AWS Academy (sandbox tidak mengizinkan pembuatan role baru).

## Penyesuaian terhadap batasan sandbox

| Rencana awal | Yang dipakai | Alasan |
| --- | --- | --- |
| EBS gp3 | gp2 | gp3 tidak tersedia di sandbox |
| Enkripsi RDS at rest | Dimatikan, diganti TLS wajib in-transit | Sandbox tidak memberi akses KMS |
| db.t3.micro | db.t4g.micro | Kelas instance yang diizinkan sandbox |
| SSH ke EC2 | Session Manager, port 22 ditutup | Akses admin lewat Systems Manager |
| Secrets Manager | File env root-only di EC2 | Bergantung pada KMS dan izin IAM yang dibatasi |
| Resource permanen | Resource sementara | Resource terhapus otomatis saat session berakhir |

## Development lokal

```bash
npm install
cp .env.example .env    # isi DB_HOST dan lainnya untuk MySQL lokal
export DB_PASSWORD=...  # password lewat environment variable, bukan di .env
npm start
npm test                # menjalankan scripts/test-api.sh ke http://localhost:3000
```

## Riwayat

- **Week 12:** desain dan setup awal ([rencana](docs/deployment-plan.md), [bukti](docs/evidence/README.md#week-12-desain-dan-setup-awal)).
- **Week 14:** deployment akhir dengan hardening aplikasi, systemd, TLS ke RDS, tanpa SSH, pengujian fungsional, persistensi, keamanan, dan recovery ([bukti](docs/evidence/README.md#week-14-as-built-deployment-akhir-dan-pengujian)).
