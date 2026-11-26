# Deployment Plan — Track A (EC2 + RDS MySQL)

## Week 12 (sekarang) — Design & AWS setup

1. Buat VPC `inventory-vpc` (10.0.0.0/16) dengan wizard "VPC and more": 2 AZ, 2 public subnet, 2 private subnet, tanpa NAT gateway.
2. Buat security group:
   - `inventory-ec2-sg`: inbound 22 (IP developer), 3000 (0.0.0.0/0).
   - `inventory-rds-sg`: inbound 3306 dari `inventory-ec2-sg` saja.
3. Buat DB subnet group `inventory-db-subnet-group` berisi 2 private subnet.
4. Buat RDS MySQL `inventory-db` (db.t3.micro, 20 GiB, Single-AZ, public access No, initial DB `inventorydb`).
5. Launch EC2 `inventory-api-server` (Amazon Linux 2023, t3.micro) di public subnet, key pair `vockey`, IAM instance profile `LabInstanceProfile`.
6. SSH ke EC2, install `nodejs`, `git`, `mariadb105`.
7. Tes konektivitas EC2 → RDS dengan `mysql -h <endpoint> -u admin -p`, buat tabel `items`.
8. Clone repo ke EC2, isi `.env`, jalankan `npm start`, tes `/health` dan endpoint CRUD.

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
