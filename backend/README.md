# Find!t Backend REST API (Node.js Express + MySQL 8)

Backend mandiri untuk aplikasi **Find!t** (Universitas Andalas) yang mematuhi aturan proyek:
* **Database Utama:** MySQL 8.0+ / MariaDB 10.11+ menggunakan skema 26 tabel ([../db/001_schema.sql](../db/001_schema.sql)).
* **Tanpa Firebase Database:** Firebase hanya digunakan untuk **Push Notification (FCM)** melalui `firebase-admin`.
* **Keamanan Anti-Pemerasan:** Tanpa field WhatsApp; chat (`claim_comments`) hanya terbuka setelah klaim `approved` dan bersifat *append-only* (tanpa endpoint edit/hapus).

## 1. Persiapan Database MySQL 8
Impor skema 26 tabel ke MySQL 8 (XAMPP / Laragon / MySQL Server):
```powershell
mysql -u root -p < ..\db\001_schema.sql
```

## 2. Konfigurasi Environment
Salin `.env.example` menjadi `.env` lalu sesuaikan kredensial MySQL dan secret JWT:
```powershell
copy .env.example .env
```
*(Opsional untuk push notification antar-HP)*: unduh file JSON **Service Account** dari Firebase Console → *Project Settings → Service Accounts*, lalu isi path-nya pada `FIREBASE_SERVICE_ACCOUNT_PATH` di `.env`.

## 3. Jalankan Server di Laptop
```powershell
npm install
npm run dev
```
Cek status server di browser: `http://localhost:3000/health`

## 4. Akses dari 2 HP Android (Laptop sebagai Server)
* **Satu Wi-Fi / Hotspot:** gunakan IP lokal laptop (cek dengan `ipconfig`), mis. `http://192.168.1.15:3000`.
* **Beda Jaringan / Kuota Seluler (HTTPS Publik Gratis):**
  ```powershell
  cloudflared tunnel --url http://localhost:3000
  ```
  Gunakan URL `https://xxxx.trycloudflare.com` yang muncul sebagai `baseUrl` aplikasi.
