# Deployment Plan: Track A (EC2 + RDS MySQL)

Dokumen ini adalah rencana dan hasil Week 12. Panduan deployment akhir (as-built Week 14) ada di [deployment-guide.md](deployment-guide.md).

## Week 12: Design & AWS setup

1. Buat VPC `inventory-vpc` (10.0.0.0/16) dengan wizard "VPC and more": 2 AZ, 2 public subnet, 2 private subnet, tanpa NAT gateway.
2. Buat security group:
   - `inventory-ec2-sg`: inbound 22 (IP developer), 3000 (0.0.0.0/0).
   - `inventory-rds-sg`: inbound 3306 dari `inventory-ec2-sg` saja.
3. Buat DB subnet group `inventory-db-subnet-group` berisi 2 private subnet.
4. Buat RDS MySQL `inventory-db` (MySQL 8.4, db.t4g.micro, 20 GiB gp2, Single-AZ, public access No, enkripsi dimatikan karena sandbox tidak memberi akses KMS, initial DB `inventorydb`, password master auto-generate).
5. Launch EC2 `inventory-api-server` (Amazon Linux 2023, t3.micro, EBS gp2 8 GiB) di public subnet dengan auto-assign public IP, key pair `vockey`, instance profile `LabInstanceProfile`. User data: `dnf update -y` lalu `dnf install -y nodejs git mariadb105` (Node 18).
6. Connect ke EC2 lewat Session Manager (paket sudah terpasang dari user data).
7. Tes konektivitas EC2 → RDS: `read -rsp "DB_PASSWORD: " DB_PASSWORD; export DB_PASSWORD`, lalu `MYSQL_PWD="$DB_PASSWORD" mysql -h <endpoint> -u admin`, buat tabel `items`.
8. Clone repo ke EC2, isi `DB_HOST` di `.env` (tanpa password), jalankan dengan password dari env var: `nohup npm start > app.log 2>&1 &`, tes `/health` dan endpoint CRUD.

## Hasil deployment Week 12

Tanggal: 26 Nov 2026, AWS Academy Cloud Foundations Sandbox (us-east-1).

- `mysql` dari EC2 ke RDS berhasil (`SHOW DATABASES`, `CREATE TABLE`, `DESCRIBE items`).
- Tes CRUD dengan curl di localhost EC2 lulus.
- `GET /health` dan `GET /items` berhasil dari browser lewat IP publik EC2.
- Resource sandbox sudah terhapus otomatis setelah session berakhir.

Bukti: [evidence/week12/](evidence/README.md#week-12-desain-dan-setup-awal).

## Tahap berikutnya (rencana)

- Jalankan aplikasi sebagai service (systemd atau pm2) supaya tetap hidup setelah reboot.
- Simpan kredensial DB di AWS Secrets Manager / SSM Parameter Store, bukan file `.env`.
- Tambah Application Load Balancer dan pindahkan EC2 ke private subnet.
- Tambah validasi input dan autentikasi sederhana pada API.

## Pengendalian biaya

- Tanpa NAT gateway, tanpa Multi-AZ, storage autoscaling mati.
- EC2 dan RDS di-stop setelah pengujian selesai (RDS: Actions → Stop temporarily).
- Resource dihapus setelah penilaian selesai.

## Rollback / cleanup

1. Terminate EC2 `inventory-api-server`.
2. Delete RDS `inventory-db` (tanpa final snapshot).
3. Hapus DB subnet group, security group, lalu VPC `inventory-vpc`.
