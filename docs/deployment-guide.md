# Deployment Guide: EC2 + RDS MySQL (as-built)

Panduan ini membangun ulang seluruh infrastruktur dari nol, sesuai kondisi akhir (as-built) yang dipakai untuk pengujian, region **us-east-1**. Rencana awal Week 12 ada di [deployment-plan.md](deployment-plan.md).

Ada dua cara yang hasilnya sama:

- **AWS CLI (dipakai untuk deployment akhir, 9 Des 2026):** satu skrip, lihat bagian 0.
- **AWS Console:** bagian 1 sampai 8, langkah demi langkah.

## 0. Deploy dengan AWS CLI

Prasyarat: AWS CLI v2 dan Node.js di laptop, Git Bash (Windows) atau shell Linux/macOS. Di AWS Academy, klik **AWS Details** → **Show** di AWS CLI, lalu salin isinya ke `~/.aws/credentials`. Kredensial ini sementara dan berganti setiap sesi lab.

```bash
DB_PASSWORD_FILE=~/rahasia/db-password bash scripts/aws-provision.sh
```

Urutan yang dijalankan skrip:

1. VPC `inventory-vpc` (10.0.0.0/16), 2 subnet public, 2 subnet private, internet gateway, route table. Tanpa NAT gateway.
2. Security group `inventory-ec2-sg` (3000 dari internet) dan `inventory-rds-sg` (3306 dari `inventory-ec2-sg`).
3. DB subnet group `inventory-db-subnet-group` (2 subnet private).
4. RDS `inventory-db` MySQL 8.4, db.t4g.micro, 20 GiB gp2, tidak publik. Password acak dibuat di `DB_PASSWORD_FILE` (di luar repo) dan tidak dicetak.
5. EC2 `inventory-api-server` t3.micro, AMI Amazon Linux 2023 terbaru (dari SSM Parameter Store), tanpa key pair, IMDSv2 wajib, `LabInstanceProfile`.
6. Menunggu EC2 running, RDS available, dan EC2 online di Systems Manager.
7. Menjalankan `setup-ec2.sh` di EC2 lewat SSM Run Command (`AWS-RunShellScript`).

ID resource disimpan di `STATE_FILE` (default `.aws-state` di sebelah file password). Waktu total sekitar 10 menit, kebanyakan menunggu RDS.

Catatan keamanan: password dikirim ke EC2 sebagai parameter Run Command, jadi tercatat di riwayat Run Command akun lab. Di akun sungguhan, ganti dengan Secrets Manager yang dibaca EC2 lewat IAM role.

Perkiraan waktu: 30 sampai 40 menit. Yang paling lama adalah pembuatan RDS (sekitar 10 menit).

## Ringkasan resource

| No | Resource | Nama | Konfigurasi utama |
| --- | --- | --- | --- |
| 1 | VPC | `inventory-vpc` | 10.0.0.0/16, 2 AZ, 2 subnet public, 2 subnet private, tanpa NAT gateway |
| 2 | Security group | `inventory-ec2-sg` | Inbound TCP 3000 dari 0.0.0.0/0. **Tidak ada port 22** |
| 3 | Security group | `inventory-rds-sg` | Inbound TCP 3306 hanya dari `inventory-ec2-sg` |
| 4 | DB subnet group | `inventory-db-subnet-group` | 2 subnet private (1a, 1b) |
| 5 | DB parameter group | default `default.mysql8.4` | Parameter group kustom tidak bisa diubah di sandbox (lihat bagian 4) |
| 6 | RDS | `inventory-db` | MySQL 8.4, db.t4g.micro, 20 GiB gp2, Single-AZ, tidak publik |
| 7 | EC2 | `inventory-api-server` | t3.micro, Amazon Linux 2023, 8 GiB gp2, tanpa key pair, `LabInstanceProfile` |

## 1. VPC

VPC → **Create VPC** → **VPC and more**:

- Name tag auto-generation: `inventory`
- IPv4 CIDR: `10.0.0.0/16`
- Number of AZs: 2 (us-east-1a, us-east-1b)
- Public subnets: 2, private subnets: 2
- NAT gateways: **None**
- VPC endpoints: **None**
- DNS hostnames dan DNS resolution: aktif

Hasilnya `inventory-vpc` dengan subnet `inventory-subnet-public1-us-east-1a` (10.0.0.0/20), `inventory-subnet-public2-us-east-1b` (10.0.16.0/20), `inventory-subnet-private1-us-east-1a` (10.0.128.0/20), `inventory-subnet-private2-us-east-1b` (10.0.144.0/20), plus internet gateway dan route table.

## 2. Security group

EC2 → Security Groups → **Create security group**, VPC `inventory-vpc`:

**`inventory-ec2-sg`**

| Type | Port | Source | Keterangan |
| --- | --- | --- | --- |
| Custom TCP | 3000 | 0.0.0.0/0 | API publik |

Outbound dibiarkan default (all traffic). EC2 butuh outbound HTTPS untuk Session Manager, `dnf`, GitHub, dan npm, serta 3306 ke RDS.

**`inventory-rds-sg`**

| Type | Port | Source | Keterangan |
| --- | --- | --- | --- |
| MYSQL/Aurora | 3306 | `inventory-ec2-sg` | Hanya dari EC2 aplikasi |

## 3. DB subnet group

RDS → Subnet groups → **Create DB subnet group**:

- Name: `inventory-db-subnet-group`
- VPC: `inventory-vpc`
- AZ: us-east-1a dan us-east-1b
- Subnet: **hanya 2 subnet private** (10.0.128.0/20 dan 10.0.144.0/20)

## 4. DB parameter group (opsional, tidak bisa di sandbox)

RDS → Parameter groups → **Create parameter group**:

- Engine type: MySQL Community, family: `mysql8.4`
- Type: DB Parameter Group
- Name: `inventory-mysql84-tls`

Lalu **Edit** parameter group tersebut, cari `require_secure_transport`, ubah menjadi `1`, simpan.

Dengan parameter ini, RDS menolak koneksi tanpa TLS. **Di AWS Academy sandbox, langkah edit ini ditolak**, jadi deployment akhir melewati bagian ini dan memakai parameter group default (`require_secure_transport = 0`). Aplikasi tetap selalu memakai TLS dengan verifikasi sertifikat dari sisi klien, jadi koneksi aplikasi ke RDS tetap terenkripsi (terukur TLS 1.3 di uji S2).

## 5. RDS MySQL

RDS → **Create database** → Standard create:

| Bagian | Isian |
| --- | --- |
| Engine | MySQL, versi 8.4.x terbaru |
| Template | Free tier / Sandbox (atau Dev/Test kalau Free tier tidak ada) |
| Availability | Single-AZ DB instance |
| DB instance identifier | `inventory-db` |
| Master username | `admin` |
| Credentials management | Self managed, centang **Auto generate password** |
| Instance class | Burstable, `db.t4g.micro` |
| Storage | General Purpose SSD (**gp2**), 20 GiB, storage autoscaling **mati** |
| Compute resource | Don't connect to an EC2 compute resource |
| VPC | `inventory-vpc` |
| DB subnet group | `inventory-db-subnet-group` |
| Public access | **No** |
| VPC security group | Choose existing: `inventory-rds-sg` saja (hapus `default`) |
| Database authentication | Password authentication |
| Monitoring | Enhanced monitoring mati |
| Additional configuration: Initial database name | `inventorydb` |
| DB parameter group | default (atau `inventory-mysql84-tls` di luar sandbox) |
| Backup | Default (retensi 1 hari) |
| Encryption | **Tidak dicentang** (KMS tidak tersedia di sandbox) |

Setelah klik Create, langsung klik **View credential details** di banner atas dan salin password-nya. Password ini hanya ditampilkan sekali. Jangan simpan di repo atau dokumen.

Tunggu status `Available`, lalu salin **Endpoint** dari tab Connectivity & security.

## 6. EC2

EC2 → **Launch instance**:

| Bagian | Isian |
| --- | --- |
| Name | `inventory-api-server` |
| AMI | Amazon Linux 2023 |
| Instance type | `t3.micro` |
| Key pair | **Proceed without a key pair** (akses lewat Session Manager) |
| VPC / Subnet | `inventory-vpc` / `inventory-subnet-public1-us-east-1a` |
| Auto-assign public IP | Enable |
| Security group | Existing: `inventory-ec2-sg` |
| Storage | 8 GiB **gp2** |
| Advanced: IAM instance profile | `LabInstanceProfile` |
| Advanced: User data | lihat di bawah |

```bash
#!/bin/bash
dnf update -y
dnf install -y nodejs git mariadb105
```

## 7. Install aplikasi lewat Session Manager

Tunggu 2 sampai 3 menit sampai instance lolos status check, lalu EC2 → pilih instance → **Connect** → tab **Session Manager** → Connect.

```bash
curl -fsSL https://raw.githubusercontent.com/razaqialkautsar/cc-inventory-api/main/scripts/setup-ec2.sh -o /tmp/setup-ec2.sh
sudo bash /tmp/setup-ec2.sh
```

Skrip akan menanyakan endpoint RDS, user (`admin`), dan password (tidak ditampilkan saat diketik). Isi skrip: [scripts/setup-ec2.sh](../scripts/setup-ec2.sh). Hasil akhirnya:

- Kode di `/opt/inventory-api` (milik root, read-only untuk aplikasi)
- Aplikasi berjalan sebagai user sistem `inventory` tanpa shell login
- Konfigurasi dan password di `/etc/inventory-api/inventory-api.env` (root, `chmod 600`), tidak ada di Git
- Koneksi ke RDS memakai TLS dengan verifikasi CA bundle RDS
- Service systemd `inventory-api`: start otomatis saat boot, restart otomatis kalau crash

Perintah yang berguna:

```bash
sudo systemctl status inventory-api       # status service
sudo journalctl -u inventory-api -f       # log aplikasi (satu baris per request)
sudo bash /opt/inventory-api/scripts/db-query.sh items   # isi tabel langsung dari RDS
sudo bash /tmp/setup-ec2.sh               # update kode ke commit terbaru dan restart
```

## 8. Verifikasi

Dari browser: `http://<public-ip>:3000/health` dan `http://<public-ip>:3000/items`.

Dari laptop (Git Bash), di root repo:

```bash
bash scripts/test-api.sh http://<public-ip>:3000
```

Rangkaian uji lengkap ada di [testing.md](testing.md).

## 9. Cleanup

Lakukan setelah semua screenshot dan video selesai. Cara cepat dengan AWS CLI:

```bash
STATE_FILE=~/rahasia/.aws-state bash scripts/aws-cleanup.sh
```

Skrip menghapus dengan urutan yang sama seperti langkah manual di bawah, lalu mencetak verifikasi (instance, RDS, VPC yang tersisa). Lewat Console, urutannya penting karena ada dependensi antar-resource:

1. **EC2** → Instances → `inventory-api-server` → Instance state → **Terminate**.
2. **RDS** → Databases → `inventory-db` → Actions → **Delete**:
   - Create final snapshot: **tidak**
   - Retain automated backups: **tidak**
   - Centang acknowledgement, ketik `delete me`
3. Tunggu RDS benar-benar terhapus (5 sampai 10 menit).
4. RDS → Subnet groups → hapus `inventory-db-subnet-group`.
5. RDS → Parameter groups → hapus `inventory-mysql84-tls` kalau dibuat.
6. EC2 → Security Groups → hapus `inventory-rds-sg` dulu, lalu `inventory-ec2-sg`. `inventory-rds-sg` merujuk `inventory-ec2-sg`, jadi urutannya harus begini.
7. VPC → Your VPCs → `inventory-vpc` → **Delete VPC**. Subnet, route table, dan internet gateway ikut terhapus.
8. Cek ulang tidak ada yang tersisa:
   - EC2 Instances: tidak ada instance running/stopped
   - EC2 Elastic IPs dan Volumes: kosong
   - RDS Databases dan Snapshots: kosong
   - VPC: hanya default VPC
9. End lab di AWS Academy.

Di sandbox AWS Academy, resource juga terhapus otomatis saat session berakhir. Cleanup manual tetap dilakukan supaya tidak ada biaya berjalan selama sesi aktif.

## Perkiraan biaya

Harga on-demand us-east-1 kalau sistem ini berjalan terus selama satu bulan (730 jam). Ini perkiraan, cek [AWS Pricing Calculator](https://calculator.aws/) untuk angka terbaru.

| Komponen | Perkiraan per bulan |
| --- | --- |
| EC2 t3.micro | ~USD 7.6 |
| EBS gp2 8 GiB | ~USD 0.8 |
| Public IPv4 (1 alamat) | ~USD 3.7 |
| RDS db.t4g.micro Single-AZ | ~USD 11.7 |
| RDS storage gp2 20 GiB | ~USD 2.3 |
| NAT gateway | USD 0 (tidak dipakai, kalau dipakai ~USD 33 + biaya data) |
| **Total** | **~USD 26** |

Untuk tugas ini resource hanya hidup beberapa jam, jadi biaya riilnya di bawah USD 1.
