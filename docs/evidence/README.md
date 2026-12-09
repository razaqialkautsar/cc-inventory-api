# Bukti Pengujian dan Deployment

## Week 14: as-built (deployment akhir dan pengujian)

Folder [`week14/`](week14). Penjelasan tiap uji ada di [docs/testing.md](../testing.md).

| File | Keterangan | Uji |
| --- | --- | --- |
| `01-lab-session.png` | Sesi AWS Academy aktif, region us-east-1 | |
| `02-vpc-resource-map.png` | Resource map `inventory-vpc`: 2 AZ, 2 subnet public, 2 subnet private, tanpa NAT gateway | S3 |
| `03-sg-ec2-inbound.png` | Inbound `inventory-ec2-sg`: hanya TCP 3000, tanpa port 22 | S3 |
| `04-sg-rds-inbound.png` | Inbound `inventory-rds-sg`: TCP 3306 hanya dari `inventory-ec2-sg` | S3 |
| `05-rds-parameter-group.png` | Parameter group `inventory-mysql84-tls`: `require_secure_transport = 1` | S2 |
| `06-rds-configuration.png` | RDS `inventory-db`: MySQL 8.4, db.t4g.micro, Publicly accessible No, subnet group private | S3 |
| `07-ec2-details.png` | EC2 `inventory-api-server`: t3.micro, tanpa key pair, `LabInstanceProfile`, SG | S3 |
| `08-ssm-setup.png` | Session Manager: akhir output `setup-ec2.sh`, service aktif dan `/health` OK | |
| `09-service-hardening.png` | `systemctl status`, proses `node` sebagai user `inventory`, file env `-rw-------` root | S3 |
| `10-browser-health.png` | `GET /health` dari browser lewat IP publik | F2 |
| `11-browser-items.png` | `GET /items` dari browser lewat IP publik | F2 |
| `12-test-api.png` | `test-api.sh` dari laptop: 20 PASS (log: `logs/12-test-api.log`) | F1 |
| `13-persistence-restart.png` | Item penanda tetap ada setelah `systemctl restart` | P1 |
| `14-ec2-reboot.png` | Setelah reboot EC2: service aktif otomatis dan item penanda masih ada | P2, R2 |
| `15-db-query-items.png` | Isi tabel `items` langsung dari RDS | P4 |
| `16-test-security.png` | `test-security.sh` dari laptop: 15 PASS (log: `logs/16-test-security.log`) | S1 |
| `17-db-tls.png` | Koneksi ke RDS memakai TLS, koneksi tanpa TLS ditolak | S2 |
| `18-recovery-crash.png` | Proses di-kill, systemd memulihkan dalam beberapa detik | R1 |
| `19-rds-reboot-watch.png` | `/health` 200 → 503 → 200 saat RDS reboot, data tetap ada (log: `logs/19-rds-reboot-watch.log`) | R3, P3 |
| `20-rds-events.png` | RDS Recent events: DB instance restarted | R3 |
| `21-sg-failure-recovery.png` | Rule 3306 dihapus: service gagal start dan terus dicoba; rule dikembalikan: pulih | R4 |
| `22-github-actions.png` | GitHub Actions hijau (Node 18 dan 22, MySQL 8.4) | C1 |
| `23-cleanup.png` | EC2 terminated, RDS terhapus, VPC terhapus | |
| `24-github-commits.png` | Riwayat commit di GitHub | |

## Week 12: desain dan setup awal

Folder [`week12/`](week12). Screenshot dari AWS Academy Cloud Foundations Sandbox (us-east-1), 26 Nov 2026.

| File | Keterangan |
| --- | --- |
| `01-sandbox-lab.png` | AWS Academy Cloud Foundations Sandbox yang dipakai (us-east-1) |
| `02-vpc-resource-map.jpg` | Resource map VPC `inventory-vpc`: 2 AZ, subnet public/private, tanpa NAT gateway |
| `03-sg-ec2-inbound.jpg` | Inbound rules `inventory-ec2-sg` (TCP 3000 dari internet, TCP 22 dari IP developer) |
| `04-sg-rds-inbound.jpg` | Inbound rules `inventory-rds-sg` (TCP 3306 hanya dari `inventory-ec2-sg`) |
| `05-db-subnet-group.jpg` | DB subnet group `inventory-db-subnet-group` berisi 2 subnet private |
| `06-rds-connectivity.jpg` | Tab connectivity RDS `inventory-db` (endpoint, Publicly accessible: No) |
| `07-ec2-instance-details.jpg` | Detail EC2 `inventory-api-server` (t3.micro, public subnet, LabInstanceProfile) |
| `08-ssm-session.png` | Koneksi ke EC2 lewat Session Manager |
| `09-ec2-to-rds-mysql-test.jpg` | Tes `mysql` dari EC2 ke RDS (`SHOW DATABASES`, `CREATE TABLE`, `DESCRIBE items`) |
| `10-health-public.png` | `GET /health` dari browser lewat IP publik EC2 |
| `10b-items-public.png` | `GET /items` dari browser lewat IP publik EC2 |
| `11-crud-test-curl.jpg` | Tes CRUD dengan curl di localhost EC2 |

Catatan: screenshot 12 Week 12 (halaman commits GitHub) diambil setelah push dan ada di laporan PDF.
