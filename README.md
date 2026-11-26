# cc-inventory-api

Inventory CRUD API untuk tugas individu Cloud Computing — Week 12 (Design & AWS Setup), **Track A: Cloud VM (EC2 + RDS MySQL)**.

## Use case

Inventaris barang (misal inventaris lab): mencatat nama barang, kategori, jumlah stok, dan lokasi penyimpanan.

## Arsitektur

```
User (browser / curl)
   │  HTTP :3000
   ▼
Internet Gateway
   │
┌──┴──────────────────── VPC inventory-vpc (10.0.0.0/16) ─────────────────────┐
│  Public subnet (us-east-1a)            Private subnets (us-east-1a, 1b)    │
│  ┌───────────────────────────┐         ┌───────────────────────────────┐   │
│  │ EC2 inventory-api-server  │ MySQL   │ RDS MySQL inventory-db        │   │
│  │ Node.js + Express         │ :3306 ─►│ database: inventorydb         │   │
│  │ SG: inventory-ec2-sg      │         │ SG: inventory-rds-sg          │   │
│  │ IAM: LabInstanceProfile   │         │ MySQL 8.4 · db.t4g.micro      │   │
│  └───────────────────────────┘         │ Public access: No             │   │
│                                        └───────────────────────────────┘   │
└────────────────────────────────────────────────────────────────────────────┘
Akses admin ke EC2: AWS Systems Manager Session Manager (bukan SSH)
```

Diagram lengkap: [docs/architecture.png](docs/architecture.png) (sumber: [docs/inventory-architecture.drawio](docs/inventory-architecture.drawio)). Bukti deployment: [docs/evidence/](docs/evidence/).

| Komponen | Detail |
| --- | --- |
| Region | us-east-1 (N. Virginia) |
| VPC | `inventory-vpc`, 10.0.0.0/16, 2 public + 2 private subnet, tanpa NAT gateway |
| EC2 | Amazon Linux 2023, t3.micro, EBS gp2 8 GiB, public subnet, instance profile `LabInstanceProfile`, akses admin via Session Manager |
| RDS | MySQL 8.4, db.t4g.micro, 20 GiB gp2, Single-AZ, private subnet group, tidak public, tanpa enkripsi (batasan sandbox) |
| SG EC2 | Inbound 22 dari IP developer, 3000 dari 0.0.0.0/0 |
| SG RDS | Inbound 3306 **hanya** dari SG EC2 |

## Entity: `items`

| Kolom | Tipe |
| --- | --- |
| id | INT, PK, auto increment |
| name | VARCHAR(100), wajib |
| category | VARCHAR(50) |
| quantity | INT, default 0 |
| location | VARCHAR(100) |
| created_at | TIMESTAMP |

## Endpoint

| Operasi | Method | Path |
| --- | --- | --- |
| Health check | GET | `/health` |
| Create | POST | `/items` |
| Read (semua) | GET | `/items` |
| Read (satu) | GET | `/items/:id` |
| Update | PUT | `/items/:id` |
| Delete | DELETE | `/items/:id` |

Contoh body `POST /items`:

```json
{ "name": "Arduino Uno", "category": "elektronik", "quantity": 10, "location": "Lab 1" }
```

## Menjalankan

```bash
npm install
cp .env.example .env   # isi DB_HOST (endpoint RDS); biarkan DB_PASSWORD kosong
read -rsp "DB_PASSWORD: " DB_PASSWORD; export DB_PASSWORD
npm start              # di EC2: nohup npm start > app.log 2>&1 &
```

`DB_PASSWORD` sebaiknya diberikan lewat environment variable (contoh `read -rsp` di atas), bukan ditulis di `.env`.

Tabel `items` dibuat otomatis saat aplikasi start. Skema lengkap ada di `schema.sql`.

## Deployment

Lihat [docs/deployment-plan.md](docs/deployment-plan.md).

## Keamanan

- File `.env` dan key `.pem` tidak di-commit (lihat `.gitignore`).
- Password database diberikan lewat environment variable, tidak disimpan di file.
- RDS tidak publik dan berada di subnet private tanpa NAT gateway.
- Database hanya bisa diakses dari EC2 lewat security group, tidak punya akses publik.
- IAM memakai `LabRole` / `LabInstanceProfile` bawaan AWS Academy Cloud Foundations Sandbox (sandbox tidak mengizinkan pembuatan IAM role baru).

## Penyesuaian terhadap batasan sandbox

Lingkungan: AWS Academy Cloud Foundations Sandbox (us-east-1).

| Rencana awal | Yang dipakai | Alasan |
| --- | --- | --- |
| EBS gp3 | gp2 | gp3 tidak tersedia di sandbox |
| Enkripsi RDS aktif | Dimatikan | Sandbox tidak memberi akses KMS |
| db.t3.micro | db.t4g.micro | Kelas instance yang diizinkan sandbox |
| SSH ke EC2 | Session Manager | Akses admin lewat Systems Manager |
| Resource permanen | Resource sementara | Resource terhapus otomatis saat session berakhir |
