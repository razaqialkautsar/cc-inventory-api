# Naskah Video Demo

Video: `544958_RazaqiAlkautsar_demo.mp4` (4 menit, 1080p), dilampirkan di paket pengumpulan. Video disusun dari rekaman Session Manager, screenshot AWS Console, dan log asli pengujian 9 Des 2026, dengan subtitle di bagian bawah. Subtitle yang sama tersedia sebagai file `.srt`.

Narasi direkam dengan suara sendiri, membaca subtitle di bawah ini sambil video diputar.

## Alur

| Waktu | Tampilan |
| --- | --- |
| 0:00 | Judul: nama, NIU, judul proyek |
| 0:06 | Diagram arsitektur as-built |
| 0:30 | AWS Console: lab, VPC resource map, security group, RDS, EC2 |
| 1:22 | Session Manager: service systemd, `/health`, CRUD dan validasi dengan curl |
| 2:07 | Uji otomatis: fungsional 20/20, keamanan 15/15, TLS |
| 2:38 | Uji failure: kill proses, reboot RDS, reboot EC2, rule SG dihapus |
| 3:20 | Data tetap ada |
| 3:28 | Desain dan trade-off |
| 3:52 | Penutup dan cleanup |

## Pembuka (dibacakan di kartu judul)

> Halo, saya Razaqi Alkautsar, NIU 544958. Ini demo proyek Cloud Computing Track A: Inventory API, REST API inventaris barang yang di-deploy di AWS dengan EC2 dan RDS MySQL.

## Narasi per subtitle

| Mulai | Teks |
| --- | --- |
| 0:06 | Arsitekturnya: satu VPC di region us-east-1 dengan subnet publik dan privat di dua AZ. |
| 0:10 | Pengguna mengakses API lewat internet gateway ke EC2 di port 3000. |
| 0:15 | RDS MySQL ada di subnet privat dan hanya bisa diakses dari EC2. |
| 0:20 | Tidak ada NAT gateway dan tidak ada SSH. |
| 0:25 | Admin masuk lewat Session Manager memakai IAM role bawaan lab. |
| 0:30 | Semua resource dibuat di AWS Academy Cloud Foundations Sandbox. |
| 0:36 | Resource map inventory-vpc: 2 subnet publik, 2 subnet privat, 1 internet gateway. |
| 0:41 | Subnet privat tidak punya rute ke internet. |
| 0:46 | Security group EC2 hanya membuka port 3000. Port 22 tidak dibuka. |
| 0:54 | Security group RDS: port 3306 hanya menerima koneksi dari security group EC2. |
| 1:02 | RDS MySQL 8.4.13, db.t4g.micro, storage 20 GiB gp2, Single-AZ. |
| 1:07 | Enkripsi at rest tidak aktif karena KMS tidak tersedia di sandbox. |
| 1:12 | EC2 t3.micro dengan Amazon Linux 2023 di subnet publik. |
| 1:17 | IMDSv2 wajib, tanpa key pair, memakai LabRole untuk Session Manager. |
| 1:22 | Untuk administrasi, aku masuk ke EC2 lewat SSM Session Manager. |
| 1:28 | Aplikasi berjalan sebagai service systemd dan aktif otomatis saat boot. |
| 1:36 | Dari browser, GET /health menjawab status ok dan database terhubung. |
| 1:43 | Create: POST /items menyimpan Arduino Uno ke RDS. |
| 1:47 | Read: GET /items menampilkan data yang baru disimpan. |
| 1:52 | Update: PUT /items/3 mengubah quantity menjadi 7. |
| 1:56 | Validasi: quantity negatif ditolak dengan pesan error yang jelas. |
| 2:01 | Delete: item 3 dihapus, lalu GET mengembalikan 404. |
| 2:07 | Uji fungsional otomatis dari laptop: 20 skenario, semuanya PASS. |
| 2:12 | Termasuk input tidak valid dan percobaan SQL injection. |
| 2:17 | Uji keamanan: 15 cek, semuanya PASS. |
| 2:20 | RDS resolve ke IP privat, port 3306 dan 22 tertutup dari internet. |
| 2:24 | Tidak ada kredensial di file maupun riwayat Git. |
| 2:28 | Koneksi aplikasi ke RDS memakai TLS 1.3 dengan verifikasi sertifikat. |
| 2:33 | Server belum memaksa TLS karena sandbox menolak perubahan parameter group. |
| 2:38 | Uji failure pertama: proses Node dimatikan paksa dengan kill -9. |
| 2:43 | systemd menyalakannya lagi dan API pulih dalam 4 detik. |
| 2:49 | Uji failure kedua: RDS di-reboot. |
| 2:54 | /health sempat 503 sekitar 14 detik, lalu pulih sendiri dan data tetap utuh. |
| 2:59 | Uji failure ketiga: EC2 di-reboot. |
| 3:04 | Service naik otomatis setelah boot dan data di RDS tetap ada. |
| 3:09 | Uji failure keempat: rule 3306 di security group RDS dihapus. |
| 3:12 | Aplikasi gagal konek, systemd terus mencoba ulang. |
| 3:16 | Setelah rule dikembalikan, API pulih dalam 6 detik. |
| 3:20 | Data uji id 2 masih ada setelah restart service, reboot RDS, dan reboot EC2. |
| 3:28 | EC2 memberi kontrol penuh atas server, RDS mengurus backup dan patch database. |
| 3:34 | Tanpa NAT gateway dan tanpa SSH: biaya lebih rendah dan celah serangan lebih kecil. |
| 3:40 | Single-AZ dan satu EC2 menekan biaya, tapi ada downtime singkat saat reboot. |
| 3:45 | Untuk produksi: ALB dengan HTTPS, Auto Scaling di 2 AZ, RDS Multi-AZ, Secrets Manager. |
| 3:52 | Setelah demo, semua resource dihapus sesuai langkah cleanup di README. |

## Penutup (setelah subtitle terakhir)

> Terima kasih.
