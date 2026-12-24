# Go-Drive — Aplikasi Reservasi & Manajemen Sewa Kendaraan

Go-Drive adalah aplikasi mobile reservasi dan manajemen sewa kendaraan berbasis **Flutter** (frontend) dan **Golang / Gin / GORM / PostgreSQL Neon** (backend) yang di-deploy pada **Vercel**. Sistem dirancang dengan pembagian **2 aktor** (`customer` dan `admin`), dilengkapi autentikasi JWT, verifikasi identitas pengguna, katalog dengan cache offline, pembayaran via unggah bukti transfer, nota digital HTML siap cetak PDF, dan notifikasi lokal.

## Tautan Penting

| Komponen | Tautan |
| :--- | :--- |
| **Repository GitHub** | https://github.com/Qoqokoi/go-drive |
| **Unduh APK Rilis (`v1.0.0`)** | https://github.com/Qoqokoi/go-drive/releases/tag/v1.0.0 |
| **Base URL API (Live)** | `https://go-drive-chi.vercel.app/api` |
| **Health Check API** | https://go-drive-chi.vercel.app/health |

## Akun Demo Pengujian

| Role | Email | Password | Status Akun |
| :--- | :--- | :--- | :--- |
| **Customer** | `user@godrive.com` | `user123` | `APPROVED` (*Verified*, dapat langsung melakukan reservasi) |
| **Admin** | `admin@godrive.com` | `admin123` | `APPROVED` (kelola armada, verifikasi pembayaran & pengguna) |

> Akun hasil registrasi baru otomatis berstatus `PENDING` dan baru bisa melakukan reservasi setelah disetujui admin melalui menu **Admin → Verif User**.

## Fitur Utama

### Customer (Pelanggan)
- **Autentikasi & Verifikasi Akun:** Registrasi dengan unggah foto KTP/SIM (`.jpg`/`.png`/`.webp`, maks 2 MB), login berbasis JWT, badge status akun (`Verified`, `Menunggu Verifikasi`, `Ditolak`), dan tombol **Cek Status** tanpa perlu login ulang.
- **Edit Profil & Foto Profil:** Ubah nama lengkap dan nomor HP, unggah foto profil wajah privat (disimpan terpisah dari dokumen KTP/SIM), serta unggah ulang KTP/SIM selama akun belum berstatus `APPROVED`.
- **Katalog Armada & Cuaca:** Daftar kendaraan dengan *pagination*, pencarian, filter kategori (`Semua`, `SUV`, `MPV`, `Sedan`, `City Car`), informasi cuaca titik jemput Ponorogo via **Open-Meteo API**, dukungan *cache offline*, dan tombol **Muat Ulang**.
- **Reservasi & Kalkulasi Otomatis:** Pemilihan rentang tanggal sewa (minimal 1 hari), pilihan layanan **Lepas Kunci** atau **Dengan Sopir** (+Rp 150.000/hari), dan pembatalan pesanan saat berstatus `MENUNGGU_BAYAR`.
- **Pembayaran & E-Receipt:** Riwayat transaksi terbagi dalam 3 tab (`Belum Bayar`, `Verifikasi`, `Selesai/Lain`), unggah bukti transfer melalui **Kamera** atau **Galeri** (`.jpg`/`.png`, maks 2 MB), dan nota digital HTML bertoken (berlaku 10 menit) yang dapat dibuka di browser untuk dicetak/disimpan sebagai PDF.
- **Notifikasi Lokal:** Notifikasi perubahan status reservasi, unggah bukti bayar, pembatalan, dan verifikasi admin (dengan *debounce* duplikasi dan pembersihan otomatis saat logout).

### Admin
- **Manajemen Armada (Tab Armada):** Tambah, edit, hapus unit kendaraan, atur ketersediaan, serta unggah foto armada langsung ke PostgreSQL (`bytea`).
- **Verifikasi Pembayaran (Tab Bayar):** Tinjau bukti transfer, **Setujui** (`DISETUJUI`, unit otomatis ditandai tidak tersedia), **Tolak** (`DITOLAK`), atau **Tandai Selesai** (`SELESAI`, unit kembali tersedia).
- **Verifikasi & Manajemen Pengguna (Tab Verif User):** Tinjau foto profil dan foto identitas secara privat, **Setujui** / **Tolak** akun pelanggan, atau **Hapus** akun yang tidak memiliki transaksi aktif (`MENUNGGU_VERIFIKASI` / `DISETUJUI`).

## Tech Stack

| Layer | Teknologi |
| :--- | :--- |
| **Frontend (Mobile)** | Flutter (Dart), Material Design 3 |
| **State Management & Jaringan** | `provider`, `dio`, `flutter_dotenv` |
| **Penyimpanan Lokal & Cache** | `flutter_secure_storage`, `shared_preferences`, `sqflite`, `cached_network_image` |
| **Media, Utilitas & Pengujian** | `image_picker`, `flutter_local_notifications`, `url_launcher`, `intl`, `flutter_test` |
| **Backend (REST API)** | Golang, Gin (`github.com/gin-gonic/gin`), GORM (`gorm.io/gorm`) |
| **Database & Deployment** | PostgreSQL (Neon, `gorm.io/driver/postgres`), Vercel |
| **Keamanan** | JWT (`github.com/golang-jwt/jwt/v5`), bcrypt (`golang.org/x/crypto/bcrypt`) |
| **API Eksternal** | Open-Meteo API (cuaca titik jemput Ponorogo) |

## Struktur Direktori

```text
go-drive/
├── go-drive-api/
│   └── main.go                            # REST API Golang (Gin + GORM + PostgreSQL Neon)
└── go-drive-app/
    ├── android/
    ├── lib/
    │   ├── main.dart
    │   ├── core/
    │   │   ├── api/
    │   │   │   └── api_client.dart
    │   │   ├── services/
    │   │   │   ├── notification_service.dart
    │   │   │   ├── storage_service.dart
    │   │   │   └── weather_service.dart
    │   │   └── utils/
    │   │       └── validators.dart
    │   └── features/
    │       ├── admin/screens/
    │       │   ├── admin_dashboard_screen.dart
    │       │   └── vehicle_form_screen.dart
    │       ├── auth/
    │       │   ├── models/user_model.dart
    │       │   ├── providers/auth_provider.dart
    │       │   └── screens/
    │       │       ├── edit_profile_screen.dart
    │       │       ├── login_screen.dart
    │       │       └── register_screen.dart
    │       ├── bookings/
    │       │   ├── models/booking_model.dart
    │       │   ├── providers/booking_provider.dart
    │       │   └── screens/history_screen.dart
    │       └── vehicles/
    │           ├── models/vehicle_model.dart
    │           ├── providers/vehicle_provider.dart
    │           └── screens/
    │               ├── catalog_screen.dart
    │               ├── home_shell.dart
    │               └── vehicle_detail_screen.dart
    ├── test/
    │   ├── validators_test.dart           # Unit test validasi form & kalkulasi harga
    │   └── widget_test.dart               # Widget test validasi form login
    ├── .env.example
    └── pubspec.yaml
```

## Dokumentasi Singkat API

| Method | Endpoint | Akses | Keterangan |
| :--- | :--- | :--- | :--- |
| `GET` | `/health` | Publik | Status layanan API |
| `POST` | `/api/auth/register` | Publik | Daftar akun (JSON atau `multipart/form-data` + `identity_photo`) |
| `POST` | `/api/auth/login` | Publik | Login dan penerbitan JWT (berlaku 72 jam) |
| `GET` | `/api/auth/me` | JWT | Ambil data profil pengguna aktif |
| `PUT` | `/api/auth/me` | JWT | Perbarui nama lengkap dan nomor HP |
| `POST` | `/api/auth/me/avatar` | JWT | Unggah foto profil (field `avatar`, maks 2 MB) |
| `POST` | `/api/auth/me/identity` | JWT | Unggah ulang foto KTP/SIM (khusus akun belum `APPROVED`) |
| `GET` | `/api/users` | Admin | Daftar akun pelanggan (diurutkan `PENDING` lebih dulu) |
| `GET` | `/api/users/:id/identity` | Owner/Admin | Foto identitas privat (`Cache-Control: private, no-store`) |
| `GET` | `/api/users/:id/avatar` | Owner/Admin | Foto profil privat (`Cache-Control: private, no-store`) |
| `PUT` | `/api/users/:id/verify` | Admin | Ubah status verifikasi (`APPROVED` / `REJECTED` / `PENDING`) |
| `DELETE` | `/api/users/:id` | Admin | Hapus akun pelanggan tanpa transaksi aktif |
| `GET` | `/api/vehicles` | Publik | Daftar kendaraan (`page`, `limit`, `category`, `search`) |
| `GET` | `/api/vehicles/:id` | Publik | Detail satu kendaraan |
| `GET` | `/api/vehicles/:id/image` | Publik | Gambar kendaraan dari database |
| `POST` | `/api/vehicles` | Admin | Tambah kendaraan baru |
| `PUT` | `/api/vehicles/:id` | Admin | Perbarui data/ketersediaan kendaraan |
| `POST` | `/api/vehicles/:id/image` | Admin | Unggah foto kendaraan (field `image`, maks 2 MB) |
| `DELETE` | `/api/vehicles/:id` | Admin | Hapus kendaraan |
| `POST` | `/api/bookings` | JWT (`APPROVED`) | Buat reservasi baru (`MENUNGGU_BAYAR`) |
| `GET` | `/api/bookings` | JWT | Daftar transaksi (customer: milik sendiri, admin: semua) |
| `POST` | `/api/bookings/:id/payment` | Owner/Admin | Unggah bukti transfer (field `receipt`, `.jpg`/`.png`, maks 2 MB) |
| `PUT` | `/api/bookings/:id/cancel` | Owner/Admin | Batalkan pesanan (khusus status `MENUNGGU_BAYAR`) |
| `PUT` | `/api/bookings/:id/verify` | Admin | Verifikasi transaksi (`DISETUJUI` / `DITOLAK` / `SELESAI`) |
| `POST` | `/api/bookings/:id/receipt-link` | Owner/Admin | Buat tautan nota HTML bertoken (berlaku 10 menit) |
| `GET` | `/api/bookings/:id/receipt?token=` | Token Nota | Render halaman E-Receipt / Invoice HTML siap cetak PDF |

## Alur Status Transaksi

| Status | Keterangan | Ketersediaan Unit |
| :--- | :--- | :--- |
| `MENUNGGU_BAYAR` | Reservasi dibuat, dapat dibatalkan atau diunggah bukti transfer | Tetap |
| `MENUNGGU_VERIFIKASI` | Bukti transfer terkirim, menunggu tindakan admin | Tetap |
| `DISETUJUI` | Pembayaran diverifikasi & disetujui admin | `is_available = false` |
| `DITOLAK` | Pembayaran ditolak admin | `is_available = true` |
| `SELESAI` | Masa sewa selesai | `is_available = true` |
| `DIBATALKAN` | Dibatalkan oleh pengguna sebelum pembayaran | Tetap |

*(Data awal di-seed otomatis oleh backend: 10 unit kendaraan di area Ponorogo dan Madiun.)*

## Menjalankan Proyek Secara Lokal

### 1. Backend (`go-drive-api`)

```bash
cd go-drive-api
export DATABASE_URL="postgres://USER:PASSWORD@HOST/DBNAME?sslmode=require"
export JWT_SECRET="ganti-dengan-secret-kuat"
export PORT=8080
go run main.go
```

`DATABASE_URL` wajib diisi. Jika `JWT_SECRET` tidak diisi saat pengembangan lokal, server memakai nilai bawaan pengembangan; selalu isi nilai rahasia kuat di lingkungan produksi (Vercel).

### 2. Frontend (`go-drive-app`)

```bash
cd go-drive-app
cp .env.example .env
```

Atur isi `.env` agar mengarah ke backend (pastikan berakhiran `/api`):

```env
BASE_URL=[https://go-drive-chi.vercel.app/api](https://go-drive-chi.vercel.app/api)
```

Instal dependensi dan jalankan aplikasi:

```bash
flutter pub get
flutter run --android-skip-build-dependency-validation
```

### 3. Pengujian & Analisis Kode

```bash
cd go-drive-app
flutter analyze --no-fatal-infos
flutter test
```

### 4. Build APK Rilis

```bash
cd go-drive-app
flutter build apk --release --android-skip-build-dependency-validation
```

Hasil build tersimpan di `go-drive-app/build/app/outputs/flutter-apk/app-release.apk`.

## Catatan Pengujian & Batasan

- **Dokumen Identitas Demo:** Untuk pengujian registrasi dan presentasi, **gunakan gambar dummy** (bukan KTP/SIM asli). Penyimpanan foto identitas saat ini menggunakan `bytea` privat di PostgreSQL tanpa enkripsi level aplikasi maupun *audit log* produksi.
- **Notifikasi Lokal:** Fitur notifikasi menggunakan `flutter_local_notifications` sehingga hanya tampil di perangkat yang melakukan aksi (bukan *push notification* lintas perangkat via Firebase Cloud Messaging).
- **Sideload APK:** Saat memasang `app-release.apk` di luar Play Store, pilih **Tetap instal** jika muncul peringatan Play Protect.
- **Mode Offline (TC-08):** Saat koneksi dimatikan, katalog tetap menampilkan data *cache* lokal (jika tersedia) disertai tombol **Muat Ulang**, sedangkan transaksi reservasi baru dinonaktifkan hingga koneksi pulih.
- **Pembayaran Demo:** Nomor rekening `BCA 1234567890 a.n. Go-Drive Rental` hanya data simulasi.
- **Pembersihan Sesi:** Daftar riwayat transaksi (`BookingProvider`) dan notifikasi lokal dibersihkan otomatis saat pengguna menekan **Keluar Sesi (Logout)**.

## Pengembang

**Muhammad Dafi Al Haq**
**Naufal Aqila Falih**
**Raja Jibran**
