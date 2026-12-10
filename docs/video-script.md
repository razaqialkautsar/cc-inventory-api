# Naskah Video Demo

Video: `544958_RazaqiAlkautsar_demo.mp4` (4 menit, 1080p), dilampirkan di paket pengumpulan. Video disusun dari rekaman Session Manager, screenshot AWS Console, dan log asli pengujian 9 Des 2026, dengan subtitle di bagian bawah. Subtitle yang sama tersedia sebagai file `.srt`.

Narasi direkam dengan suara sendiri lalu dipotong per kalimat dan diselaraskan dengan subtitle. Bagian desain dan trade-off belum ada narasinya, jadi hanya tampil sebagai teks dan subtitle.

## Alur

| Waktu | Tampilan |
| --- | --- |
| 0:00 | Judul: nama, NIU, judul proyek |
| 0:04 | Diagram arsitektur as-built |
| 0:28 | AWS Console: lab, VPC resource map, security group, RDS, EC2 |
| 1:21 | Session Manager: service systemd, `/health`, CRUD dan validasi dengan curl |
| 2:04 | Uji otomatis: fungsional 20/20, keamanan 15/15, TLS |
| 2:39 | Uji failure: kill proses, reboot RDS, reboot EC2, rule SG dihapus |
| 3:24 | Data tetap ada |
| 3:32 | Desain dan trade-off |
| 3:56 | Penutup dan cleanup |

## Narasi per subtitle

| Mulai | Teks |
| --- | --- |
| 0:04 | Arsitekturnya: satu VPC di region us-east-1 dengan subnet publik dan privat di dua AZ. |
| 0:10 | Pengguna mengakses API lewat internet gateway ke EC2 di port 3000. |
| 0:15 | RDS MySQL ada di subnet privat dan hanya bisa diakses dari EC2. |
| 0:21 | Tidak ada NAT gateway dan tidak ada SSH. |
| 0:24 | Admin masuk lewat Session Manager memakai IAM role bawaan lab. |
| 0:28 | Semua resource dibuat di AWS Academy. |
| 0:32 | Resource map inventory-vpc: 2 subnet publik, 2 subnet privat, 1 internet gateway. |
| 0:38 | Subnet privat tidak punya rute ke internet. |
| 0:42 | Security group EC2 hanya membuka port 3000. Port 22 tidak dibuka. |
| 0:48 | Security group RDS: port 3306 hanya menerima koneksi dari security group EC2. |
| 0:55 | RDS MySQL 8.4.13, db.t4g.micro, storage 20 GiB gp2, Single-AZ. |
| 1:04 | Enkripsi at rest tidak aktif karena KMS tidak tersedia di sandbox. |
| 1:10 | EC2 t3.micro dengan Amazon Linux 2023 di subnet publik. |
| 1:16 | IMDSv2 wajib, tanpa key pair, memakai LabRole untuk Session Manager. |
| 1:21 | Untuk administrasi, saya masuk ke EC2 lewat SSM Session Manager. |
| 1:27 | Aplikasi berjalan sebagai service systemd dan aktif otomatis saat boot. |
| 1:32 | Dari browser, GET /health menjawab status ok dan database terhubung. |
| 1:38 | Create: POST /items menyimpan Arduino Uno ke RDS. |
| 1:43 | Read: GET /items menampilkan data yang baru disimpan. |
| 1:48 | Update: PUT /items/3 mengubah quantity menjadi 7. |
| 1:54 | Validasi: quantity negatif ditolak dengan pesan error yang jelas. |
| 1:59 | Delete: item 3 dihapus, lalu GET mengembalikan 404. |
| 2:04 | Uji fungsional otomatis dari laptop: 20 skenario, semuanya PASS. |
| 2:10 | Termasuk input tidak valid dan percobaan SQL injection. |
| 2:14 | Uji keamanan: 15 cek, semuanya PASS. |
| 2:18 | RDS resolve ke IP privat, port 3306 dan 22 tertutup dari internet. |
| 2:25 | Tidak ada kredensial di file maupun riwayat Git. |
| 2:29 | Koneksi aplikasi ke RDS memakai TLS 1.3 dengan verifikasi sertifikat. |
| 2:34 | Server belum memaksa TLS karena sandbox menolak perubahan parameter group. |
| 2:39 | Uji failure pertama: proses Node dimatikan paksa dengan kill -9. |
| 2:45 | systemd menyalakannya lagi dan API pulih dalam 4 detik. |
| 2:50 | Uji failure kedua: RDS di-reboot. |
| 2:52 | /health sempat 503 sekitar 14 detik, lalu pulih sendiri dan data tetap utuh. |
| 2:58 | Uji failure ketiga: EC2 di-reboot. |
| 3:05 | Service naik otomatis setelah boot dan data di RDS tetap ada. |
| 3:09 | Uji failure keempat: rule 3306 di security group RDS dihapus. |
| 3:15 | Aplikasi gagal konek, systemd terus mencoba ulang. |
| 3:20 | Setelah rule dikembalikan, API pulih dalam 6 detik. |
| 3:24 | Data uji id 2 masih ada setelah restart service, reboot RDS, dan reboot EC2. |
| 3:32 | EC2 memberi kontrol penuh atas server, RDS mengurus backup dan patch database. |
| 3:38 | Tanpa NAT gateway dan tanpa SSH: biaya lebih rendah dan celah serangan lebih kecil. |
| 3:44 | Single-AZ dan satu EC2 menekan biaya, tapi ada downtime singkat saat reboot. |
| 3:50 | Untuk produksi: ALB dengan HTTPS, Auto Scaling di 2 AZ, RDS Multi-AZ, Secrets Manager. |
| 3:56 | Setelah demo, semua resource dihapus. |
