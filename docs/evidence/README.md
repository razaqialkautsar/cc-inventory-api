# Bukti Pengujian dan Deployment

## Week 14: as-built (deployment akhir dan pengujian)

Folder [`week14/`](week14). Deployment dan pengujian dilakukan 9 Des 2026 (UTC) di AWS Academy Cloud Foundations Sandbox, region us-east-1. Penjelasan tiap uji ada di [docs/testing.md](../testing.md).

Infrastruktur dibuat dengan `scripts/aws-provision.sh`, dan sebagian besar uji dijalankan dari laptop dengan AWS CLI dan SSM Run Command. Karena itu sebagian besar bukti berupa log teks asli (folder `logs/`), dilengkapi screenshot Console dan browser.

### Screenshot

| File | Keterangan | Uji |
| --- | --- | --- |
| `01-lab-session.jpg` | Sesi AWS Academy Cloud Foundations Sandbox aktif | |
| `02-vpc-resource-map.jpg` | Resource map `inventory-vpc`: 2 AZ, 2 subnet public, 2 subnet private, tanpa NAT gateway | S3 |
| `03-sg-ec2-inbound.jpg` | Inbound `inventory-ec2-sg`: hanya TCP 3000, tanpa port 22 | S3 |
| `04-sg-rds-inbound.jpg` | Inbound `inventory-rds-sg`: TCP 3306 hanya dari `inventory-ec2-sg` | S3 |
| `06-rds-configuration.jpg` | RDS `inventory-db`: MySQL 8.4.13, db.t4g.micro, Publicly accessible No | S3 |
| `07-ec2-details.jpg` | EC2 `inventory-api-server`: t3.micro, tanpa key pair, `LabInstanceProfile`, IMDSv2 | S3 |
| `07b-ec2-ami.jpg` | AMI Amazon Linux 2023 yang dipakai EC2 | S3 |
| `10-browser-health.jpg` | `GET /health` dari browser lewat IP publik | F2 |
| `11-browser-items.jpg` | `GET /items` dari browser lewat IP publik | F2 |

### Log (`logs/`)

| File | Isi | Uji |
| --- | --- | --- |
| `03-04-security-groups.json` | Rule inbound kedua security group dari `describe-security-groups` | S3 |
| `05-db-subnet-group.json` | DB subnet group berisi 2 subnet private | S3 |
| `06-rds-describe.json` | Konfigurasi RDS: `PubliclyAccessible: false`, Single-AZ, backup 1 hari, `StorageEncrypted: false` | S3 |
| `07-ec2-describe.json` | Konfigurasi EC2: tanpa key pair, IMDSv2 `required`, `LabInstanceProfile` | S3 |
| `09-service-hardening.log` | `systemctl status`, proses `node` sebagai user `inventory`, file env `-rw-------` root, log "koneksi DB TLS" | S3 |
| `12-test-api.log` | `test-api.sh` dari laptop ke IP publik: 20 PASS | F1 |
| `13-persistence-restart.log` | Item penanda id 2 tetap ada setelah `systemctl restart` | P1 |
| `14-ec2-reboot.log` | Reboot EC2: service aktif otomatis setelah boot, item penanda masih ada | P2, R2 |
| `14-ec2-reboot-watch.log` | `/health` dipantau dari laptop selama reboot EC2: 200 → tidak menjawab → 200 | R2 |
| `15-db-query-items.log` | Isi tabel `items` langsung dari RDS | P4 |
| `16-test-security.log` | `test-security.sh` dari laptop: 15 PASS | S1 |
| `17-db-tls.log` | TLSv1.3 `TLS_AES_256_GCM_SHA384`, `require_secure_transport = 0` (batasan sandbox) | S2 |
| `18-recovery-crash.log` | `kill -9`, systemd memulihkan dalam 4 detik | R1 |
| `19-rds-reboot-action.log` | Perintah reboot RDS dan cek item penanda setelahnya | R3, P3 |
| `19-rds-reboot-watch.log` | `/health` 200 → 503 → 200 selama reboot RDS | R3 |
| `20-rds-events.log` | Event RDS: DB instance shutdown dan restarted | R3 |
| `21-sg-failure-recovery.log` | Rule 3306 dihapus: `ETIMEDOUT` dan restart berulang; rule dikembalikan: pulih 6 detik | R4 |

Nomor 05 (parameter group) dan 08 tidak ada screenshotnya: parameter group tidak bisa diubah di sandbox, dan setup EC2 berjalan lewat Run Command (outputnya tercermin di log 09). Rekaman Session Manager langsung ada di video demo.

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
