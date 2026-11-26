# Bukti AWS (Week 12)

Screenshot dari AWS Academy Cloud Foundations Sandbox (us-east-1), 26 Nov 2026.

| File | Keterangan |
| --- | --- |
| `02-vpc-resource-map.jpg` | Resource map VPC `inventory-vpc`: 2 AZ, subnet public/private, tanpa NAT gateway |
| `03-sg-ec2-inbound.jpg` | Inbound rules `inventory-ec2-sg` (TCP 3000 dari internet, TCP 22 dari IP developer) |
| `04-sg-rds-inbound.jpg` | Inbound rules `inventory-rds-sg` (TCP 3306 hanya dari `inventory-ec2-sg`) |
| `05-db-subnet-group.jpg` | DB subnet group `inventory-db-subnet-group` berisi 2 subnet private |
| `06-rds-connectivity.jpg` | Tab connectivity RDS `inventory-db` (endpoint, Publicly accessible: No) |
| `07-ec2-instance-details.jpg` | Detail EC2 `inventory-api-server` (t3.micro, public subnet, LabInstanceProfile) |
| `09-ec2-to-rds-mysql-test.jpg` | Tes `mysql` dari EC2 ke RDS (`SHOW DATABASES`, `CREATE TABLE`, `DESCRIBE items`) |
| `10-browser-health-public-ip.jpg` | `GET /health` dari browser lewat IP publik EC2 |
| `10b-browser-items-public-ip.jpg` | `GET /items` dari browser lewat IP publik EC2 |
| `11-crud-test-curl.jpg` | Tes CRUD dengan curl di localhost EC2 |

Catatan: screenshot 01 dan 08 tidak disertakan di repo. Screenshot 12 (halaman commits GitHub) diambil setelah push dan ada di laporan PDF.
