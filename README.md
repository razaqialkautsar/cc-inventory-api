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
│  │ IAM: LabInstanceProfile   │         │ Public access: No             │   │
│  └───────────────────────────┘         └───────────────────────────────┘   │
└────────────────────────────────────────────────────────────────────────────┘
```

| Komponen | Detail |
| --- | --- |
| Region | us-east-1 (N. Virginia) |
| VPC | `inventory-vpc`, 10.0.0.0/16, 2 public + 2 private subnet, tanpa NAT gateway |
| EC2 | Amazon Linux 2023, t3.micro, public subnet, IAM instance profile `LabInstanceProfile` |
| RDS | MySQL 8.0, db.t3.micro, 20 GiB, Single-AZ, private subnet group, tidak public |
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
cp .env.example .env   # isi DB_HOST (endpoint RDS) dan DB_PASSWORD
npm start
```

Tabel `items` dibuat otomatis saat aplikasi start. Skema lengkap ada di `schema.sql`.

## Deployment

Lihat [docs/deployment-plan.md](docs/deployment-plan.md).

## Keamanan

- File `.env` dan key `.pem` tidak di-commit (lihat `.gitignore`).
- Database hanya bisa diakses dari EC2 lewat security group, tidak punya akses publik.
- IAM memakai `LabRole` / `LabInstanceProfile` bawaan AWS Academy Learner Lab (Learner Lab tidak mengizinkan pembuatan IAM role baru).
