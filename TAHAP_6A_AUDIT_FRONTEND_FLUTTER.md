# TAHAP 6A — LAPORAN AUDIT FRONTEND FLUTTER

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Lokasi Frontend**: `C:\Users\yusti\OneDrive\Documents\SEMESTER 7\SISTEM ANDROID TUGAS AKHIR\presensi_prj_mobile`  
**Backend Acuan**: Laravel 12 — `C:\NewLaragon\laragonFresh\www\presensi-prj-api` (Tahap 1–5.1 selesai: 3 Role `admin`, `hr`, `karyawan`; 80 API routes; 18 PHPUnit tests / 217 assertions; 31 skenario MySQL PASS; Gaussian Naïve Bayes `prototype-1.0`)  
**Tanggal Audit**: 22 Desember 2026  
**Status Audit**: *Read-only* — tidak ada satu baris pun kode Flutter, konfigurasi, maupun kontrak backend yang diubah.

---

## Ringkasan Eksekutif

Aplikasi Flutter saat ini berjalan stabil secara teknis (**`flutter analyze`: 0 issues**, **`flutter test`: 17/17 lulus**) untuk alur MVP dasar (Login, Presensi Masuk/Pulang GPS, Status Hari Ini, Rekapitulasi Bulanan, Klasifikasi, dan Evaluasi Prototipe).

Namun, pasca penyelesaian **Backend Tahap 1–5.1 (80 API routes & RBAC 3 role: `admin`, `hr`, `karyawan`)**, audit menemukan **ketidakcocokan kritis pada lapisan Role/RBAC** dan **kesenjangan cakupan integrasi API (baru 14 dari 80 endpoint terhubung = 17,5%)**:

- **Temuan Critical**: **4 temuan** (termasuk bentrok hak akses `admin` vs `hr` pada `recalculate` & `classify` yang kini khusus `hr`, serta role `hr` belum dikenali di Flutter sehingga HR masuk ke Dashboard Karyawan).
- **Temuan High**: **5 temuan** (belum ada 3 dashboard terpisah, 66 endpoint backend belum terintegrasi, keamanan GPS/mock location & `openAppSettings`, bug auto-overwrite IP `192.168.*`, dan celah `mounted` check di async dialog).
- **Temuan Medium**: **6 temuan** (belum ada state management & `ApiClient` terpusat, file monolitik `dashboard_screen.dart` 78 KB, multi-lokasi belum didukung, teks teknis/hardcode di UI, input ID karyawan manual, dan pagination belum ada).
- **Temuan Low**: **3 temuan** (identitas app Android/iOS default, kebutuhan dependency terukur untuk file upload/export, dan field DTO `formattedDurasi` tidak terpakai).

---

## 1. Struktur Project Flutter

### 1.1 Daftar Folder & File Source Code (`lib/` & `test/`)

Total terdapat **17 file Dart** di `lib/` dan **1 file test** di `test/`:

```text
presensi_prj_mobile/
├── pubspec.yaml                                  # Dependensi & konfigurasi proyek
├── analysis_options.yaml                         # Lint rules (flutter_lints ^6.0.0)
├── android/app/src/main/AndroidManifest.xml      # Izin INTERNET, FINE/COARSE LOCATION, cleartextTraffic=true
├── android/app/build.gradle.kts                  # applicationId com.example.presensi_prj_mobile
├── ios/Runner/Info.plist                         # Belum memiliki NSLocationWhenInUseUsageDescription
├── lib/
│   ├── main.dart                                 # (6.8 KB) Entry point, ThemeData, AuthGate (splash & session guard)
│   ├── config/
│   │   └── api_config.dart                       # (2.1 KB) Base URL, timeout 12s, 14 getter endpoint
│   ├── models/
│   │   ├── user_model.dart                       # (1.3 KB) Model user login dasar
│   │   ├── work_location_model.dart              # (1.7 KB) Model lokasi kerja / geofence
│   │   ├── attendance_model.dart                 # (4.6 KB) Model presensi harian
│   │   ├── attendance_summary_model.dart         # (7.2 KB) Model rekap bulanan (5 fitur nullable + field Laravel aktual)
│   │   └── classification_model.dart             # (13.6 KB) Model hasil klasifikasi, batch/rejected, & evaluasi model
│   ├── screens/
│   │   ├── login_screen.dart                     # (21.2 KB) Form login & dialog konfigurasi Base URL
│   │   ├── dashboard_screen.dart                 # (78.2 KB) Dashboard tunggal (Karyawan + Panel Admin sederhana)
│   │   ├── attendance_summary_screen.dart        # (37.9 KB) Rekap presensi bulanan + kartu hari ini + recalculate
│   │   ├── classification_screen.dart            # (47.9 KB) Daftar/detail hasil klasifikasi + eksekusi classify
│   │   └── model_evaluation_screen.dart          # (19.1 KB) Status prototipe, model_info, audit_data, evaluation==null
│   └── services/
│       ├── token_storage_service.dart            # (1.9 KB) Wrapper FlutterSecureStorage (token & custom_base_url)
│       ├── auth_service.dart                     # (7.4 KB) Login, GET /user, logout lokal
│       ├── location_service.dart                 # (3.4 KB) Sensor GPS Geolocator & izin lokasi
│       ├── attendance_service.dart               # (14.0 KB) Work location, validate GPS, check-in, check-out, today
│       ├── attendance_summary_service.dart       # (11.0 KB) GET/detail/recalculate attendance-summaries
│       └── classification_service.dart           # (14.9 KB) GET/detail/classify/evaluation classifications
└── test/
    └── widget_test.dart                          # (28.7 KB) 17 unit & widget test (seluruhnya lulus)
```

### 1.2 Arsitektur & Pemisahan Layer Saat Ini
- **Layer yang sudah ada**: `config/`, `models/`, `screens/`, `services/`.
- **Layer yang belum ada**: `widgets/` (komponen UI reusable), `providers/` atau `state/` (state management terpusat), `theme/` (konstanta warna & tipografi terpusat), `utils/` (formatter tanggal/angka/helper), serta `core/network/` (`ApiClient` terpusat).
- **State Management**: Murni `StatefulWidget` + `setState()` lokal di tiap screen dan variabel global statis `ApiConfig.baseUrl`.
- **Navigasi**: Conditional rendering di `AuthGate` (`Splash` → `LoginScreen` ↔ `DashboardScreen`) + `Navigator.push(MaterialPageRoute(...))` langsung dari `DashboardScreen` ke 3 screen anak. Belum ada router terpusat / role-based shell.

### 1.3 Library & Dependency (`pubspec.yaml`)
- `flutter` SDK (Dart `^3.13.5`)
- `cupertino_icons: ^1.0.8`
- `http: ^1.6.0`
- `flutter_secure_storage: ^11.2.0`
- `geolocator: ^14.1.2`
- `dev_dependencies`: `flutter_test`, `flutter_lints: ^6.0.0`

---

## 2. Daftar Halaman dan Fitur yang Sudah Tersedia

| No | Halaman | File | Sumber Data | Fitur yang Berjalan | Keterbatasan Saat Ini |
|---|---|---|---|---|---|
| 1 | **AuthGate / Splash** | `lib/main.dart` | Secure Storage + `GET /api/user` | Memuat `custom_base_url`, cek token, validasi sesi ke server, arahkan ke Login/Dashboard. | Tidak membedakan offline vs token tidak valid; belum memakai `GET /api/profile`. |
| 2 | **Login Screen** | `lib/screens/login_screen.dart` | `POST /api/login` | Validasi form, toggle password, loading state, pesan error, dialog ubah Base URL (Wi-Fi/ADB/Emulator). | Belum menangani `HTTP 429` (`throttle:5,1`); bug auto-overwrite IP `192.168.*`. |
| 3 | **Dashboard Screen** | `lib/screens/dashboard_screen.dart` | `GET /work-locations`, `GET /attendances/today`, `POST /locations/validate`, `POST /check-in`, `POST /check-out` | Jam real-time, kartu sapaan, status presensi hari ini, tombol Check-In & Check-Out GPS, info 1 lokasi geofence, kartu AI Naïve Bayes, Panel Admin sederhana, Profil BottomSheet, Logout lokal. | **Role `hr` masuk ke tampilan Karyawan**; Admin menampilkan tombol aksi HR (403); file sangat besar (78 KB); jam operasional hardcode `08:00 - 17:00 WIB`; hanya ambil 1 lokasi kantor. |
| 4 | **Attendance Summary Screen** | `lib/screens/attendance_summary_screen.dart` | `GET /attendance-summaries`, `GET /attendance-summaries/{id}`, `POST /attendance-summaries/recalculate`, `GET /attendances/today` | Filter bulan/tahun, daftar rekap 5 fitur nullable (`-` bila `null`), detail bottom sheet, kartu Presensi Hari Ini (Karyawan), dialog Hitung Ulang & aksi Klasifikasi per summary. | Tombol **Hitung Ulang** & **Klasifikasi** dicek via `_isAdmin` (sekarang khusus **`role:hr`** di backend → Admin kena 403, HR tidak melihat tombol!); belum ada pagination. |
| 5 | **Classification Screen** | `lib/screens/classification_screen.dart` | `GET /classifications`, `GET /classifications/{id}`, `POST /classifications/classify` | Banner warning prototipe, filter bulan/tahun, daftar hasil (`Gaussian Naive Bayes`, `model_version`), detail `skor_log_posterior` & `probabilitas_tertinggi`, dialog eksekusi 3 mode (Batch/Employee+Periode/Summary), error handling 422 (`missing_features` & `rejected`) & 404. | Tombol **Jalankan Klasifikasi** dicek via `_isAdmin` (kini khusus **`role:hr`** di backend!); input karyawan masih ketik angka ID manual; belum ada filter `kelas_prediksi` atau `id_department`; belum ada pagination. |
| 6 | **Model Evaluation Screen** | `lib/screens/model_evaluation_screen.dart` | `GET /classifications/evaluation` | Menampilkan status prototipe, warning metodologis, `model_info` (versi `prototype-1.0`, 5 fitur, distribusi latih 121/3/1, catatan metodologis), `audit_data`, dan aman saat `evaluation == null`. | Akses tombol di Dashboard & ClassificationScreen hanya muncul untuk `admin`, padahal backend mengizinkan **`admin` dan `hr`**. |

---

## 3. Status Integrasi API (Pencocokan terhadap 80 Route Backend Terbaru)

### 3.1 Ringkasan Cakupan
- **Total route API backend**: **80 routes** (1 publik, 19 semua role aktif, 4 khusus `karyawan`, 13 `admin,hr` read-only, 8 khusus `hr`, 35 khusus `admin`).
- **Sudah dipanggil Flutter**: **14 routes (17,5%)** — 12 sesuai kontrak dasar, **2 bentrok hak akses role (`admin` vs `hr`)**.
- **Belum diintegrasikan di Flutter**: **66 routes (82,5%)**.

### 3.2 Matriks Pencocokan Detail per Domain

| Domain | Endpoint Backend Terbaru | Status di Flutter | Kesesuaian Kontrak & Temuan |
|---|---|---|---|
| **Login & Profil** | `POST /api/login` (`throttle:5,1`), `GET /api/user`, `POST /api/logout`, `GET /api/profile`, `PUT /api/profile/password` | **Parsial (2/5)** | `POST /login` & `GET /user` cocok. **Temuan**: `POST /logout` belum dipanggil (`AuthService.logout()` hanya lokal); `GET /profile` (data departemen, jabatan, `active_schedule`) & `PUT /profile/password` belum dipakai; `HTTP 429` belum ditangani. |
| **Karyawan** | `GET /employees`, `GET /employees/{id}` (`admin,hr`), `POST/PUT/PATCH/DELETE /employees` (`admin`) | **Belum Terhubung (0/5)** | Belum ada model lengkap `EmployeeModel`, service, maupun UI CRUD Admin / read-only HR. |
| **Lokasi Kerja & Validasi GPS** | `GET /work-locations`, `GET /work-locations/{id}`, `POST /locations/validate`, `POST/PUT/PATCH/DELETE /work-locations` (`admin`) | **Parsial (2/6)** | `GET /work-locations` & `POST /locations/validate` cocok 100%. Flutter hanya memakai elemen pertama (`list.first`). CRUD lokasi Admin & `?include_inactive=1` belum ada. |
| **Check-In & Check-Out** | `POST /attendances/check-in` (`role:karyawan`), `POST /attendances/check-out` (`role:karyawan`) | **Terhubung & Cocok (2/2)** | Status `201` (check-in) & `200` (check-out), request body, serta response JSON cocok. Backend kini menambah validasi kalender libur/OFF & status `Izin`/`Sakit` (mengembalikan `422` dengan `message` jelas — sudah tampil di dialog Flutter). |
| **Attendance Today & History** | `GET /attendances/today`, `GET /attendances`, `GET /attendances/{id}` | **Parsial (1/3)** | `GET /attendances/today` cocok 100%. **`GET /attendances` & `/{id}` (riwayat harian + filter tanggal, status, karyawan, departemen) SUDAH tersedia di backend tetapi belum dipakai Flutter.** |
| **Attendance Summaries** | `GET /attendance-summaries`, `GET /attendance-summaries/{id}`, `POST /attendance-summaries/recalculate` (**`role:hr`**, `throttle:30,1`) | **Terhubung — Bentrok Role (3/3)** | Parsing JSON 5 fitur nullable, `tanggal_mulai` → `periode`, `bulan` & `tahun` integer sudah cocok. **CRITICAL**: `recalculate` kini khusus `role:hr`, sedangkan Flutter menampilkannya hanya untuk `admin` (Admin kena `403`, HR tidak punya tombol). Filter `id_department` & pagination belum ada. |
| **Classifications** | `GET /classifications`, `GET /classifications/{id}`, `POST /classifications/classify` (**`role:hr`**, `throttle:30,1`), `GET /classifications/evaluation` (**`role:admin,hr`**) | **Terhubung — Bentrok Role (4/4)** | Parsing `skor_log_posterior`, `model_version`, `warning`, `missing_features`, `rejected`, dan `evaluation == null` cocok 100%. **CRITICAL**: `classify` kini khusus `role:hr` (Flutter hanya tampilkan ke `admin` → 403); `evaluation` boleh untuk `admin` & `hr` (Flutter sembunyikan dari `hr`). |
| **Overtime** | `GET /overtimes`, `GET /overtimes/{id}`, `POST /overtimes/{id}/approve\|reject` (`role:hr`) | **Belum Terhubung (0/4)** | Belum ada model, service, maupun UI (lihat lembur Karyawan/Admin/HR & approval HR). |
| **Leave Requests (Izin/Sakit)** | `GET /leave-requests`, `GET /leave-requests/{id}`, `POST /leave-requests` (`role:karyawan`, multipart lampiran), `POST /leave-requests/{id}/approve\|reject` (`role:hr`) | **Belum Terhubung (0/5)** | Belum ada model, service multipart upload (`pdf/jpg/png` max 2MB), UI pengajuan Karyawan, maupun verifikasi HR. |
| **Work Schedules & Day Offs** | `GET /my-schedule` (`role:karyawan`), `GET/POST/PUT/DELETE /work-schedules`, `/employee-work-schedules`, `/employee-day-offs` | **Belum Terhubung (0/15)** | Belum ada integrasi jadwal kerja pribadi (jam kerja masih hardcode `08:00 - 17:00 WIB`), CRUD jadwal/shift, assignment, maupun jadwal OFF khusus Admin. |
| **Holidays** | `GET /holidays`, `GET /holidays/{id}`, `POST/PUT/PATCH/DELETE /holidays` (`admin`) | **Belum Terhubung (0/5)** | Belum ada tampilan kalender hari libur maupun CRUD Admin. |
| **Reports & Export** | `GET /reports/attendances`, `GET /reports/classifications` (`admin,hr`), `GET /reports/.../export?format=csv\|pdf` (`role:hr`, `throttle:30,1`) | **Belum Terhubung (0/4)** | Belum ada layar laporan operasional maupun fitur unduh/buka ekspor CSV & PDF. |
| **Master Organisasi, Users, & Audit Trail** | `users` (6), `departments` (5), `positions` (5), `activity-logs` (2) | **Belum Terhubung (0/18)** | Belum ada UI/service Manajemen User & Role, Departemen, Jabatan, maupun Activity Logs Admin. |

---

## 4. Status Autentikasi dan Audit Role

### 4.1 Audit Autentikasi
- **Login (`POST /api/login`)**: Berfungsi baik, menyimpan Bearer token di `FlutterSecureStorage` (Android Keystore / iOS Keychain) tanpa mencetak password atau token ke log.
- **Startup Session (`AuthGate`)**: Sudah memuat `custom_base_url` sebelum memanggil `GET /api/user`. Jika `401`, token dihapus dan user diarahkan ke `LoginScreen`.
- **Celah Autentikasi yang Ditemukan**:
  1. **Logout hanya lokal** — tidak memanggil `POST /api/logout`, sehingga token tetap aktif di tabel `personal_access_tokens` dan aktivitas logout tidak tercatat di `activity_logs`.
  2. **Tidak ada penanganan global `401` / `403` (akun nonaktif via `active.user`)** setelah masuk ke Dashboard/screen anak.
  3. **Offline saat startup diperlakukan sama dengan token tidak valid** (`fetchUserProfile()` mengembalikan `null` saat `SocketException`/`Timeout`, melempar user ke `LoginScreen` tanpa pesan koneksi).
  4. **Role hanya disimpan di memori (`UserModel`)** selama sesi berjalan (tidak bermasalah selama `GET /api/user` selalu dipanggil saat startup, namun sebaiknya diganti/diperkaya dengan `GET /api/profile` untuk memuat nama lengkap, departemen, jabatan, dan jadwal aktif).

### 4.2 Audit Role (`admin` vs `hr` vs `karyawan`)

| Role | Perilaku Backend Terbaru | Perilaku Flutter Saat Ini | Status |
|---|---|---|---|
| **`admin`** | Konfigurasi sistem & master data (`users`, `employees`, `departments`, `positions`, `work-locations`, `work-schedules`, `employee-work-schedules`, `holidays`, `employee-day-offs`, `activity-logs`), read-only monitoring (`attendances`, `overtimes`, `leave-requests`, `summaries`, `classifications`, `evaluation`, `reports`). **TIDAK boleh** `check-in/out`, `recalculate`, `classify`, `approve/reject`, `export`. | Melihat **Panel Administrator** (tanpa check-in/out), tetapi **salah menampilkan tombol aksi khusus HR** (`Hitung Ulang Rekap`, `Jalankan Klasifikasi`) yang menghasilkan **HTTP 403**, serta belum punya menu master data & activity logs. | **CRITICAL — Salah Hak Akses Tombol** |
| **`hr`** | Operasional SDM & kedisiplinan: read-only master data, monitoring presensi, **verifikasi izin/sakit**, **approve/reject lembur**, **recalculate rekap**, **eksekusi klasifikasi Gaussian NB**, **evaluasi model**, **laporan & ekspor CSV/PDF**. **TIDAK boleh** `check-in/out` dan **TIDAK boleh** ubah master data Admin. | **Tidak dikenali sama sekali!** Masuk ke cabang `else` (Dashboard **Karyawan**), melihat tombol Check-In/Check-Out (403), dan **tidak dapat mengakses** Hitung Ulang Rekap, Jalankan Klasifikasi, maupun Evaluasi Model. | **CRITICAL — Role HR Belum Didukung** |
| **`karyawan`** | Presensi GPS (`check-in`/`check-out`), `today`, `my-schedule`, ajukan `leave-requests`, lihat data pribadi (`attendances`, `leave-requests`, `overtimes`, `attendance-summaries`, `classifications`, `holidays`, `day-offs`, `profile`, `password`). | Dashboard Karyawan berjalan baik untuk Check-In, Check-Out, Status Hari Ini, Rekap Bulanan pribadi, dan Hasil Klasifikasi pribadi. Belum punya Riwayat Harian, Jadwal Pribadi, Pengajuan Izin/Sakit, Lembur pribadi, Profil lengkap, & Ubah Password. | **Parsial — Dasar Berjalan Baik** |

---

## 5. Temuan UI/UX

1. **Konsistensi Visual (Positif)**: Palet warna korporat (Navy `#0D1B2A`, Emas `#D4AF37`, Abu-abu terang `#F4F6F9`, Putih) konsisten, kartu rapi dengan border lembut, responsivitas diuji hingga layar kecil `320x640`, dan disclaimer prototipe Gaussian Naïve Bayes ditampilkan dengan jujur (tidak mengklaim akurasi produksi).
2. **Kelemahan UI/UX yang Ditemukan**:
   - **Navigasi Belum Skalabel untuk 3 Role & Banyak Modul**: `NavigationBar` hanya punya 3 item (`Beranda`, `Riwayat`/`Rekap`, `Profil`). Untuk Admin (10+ modul master data + log) dan HR (monitoring, verifikasi, rekap, klasifikasi, laporan), dibutuhkan navigasi terstruktur (Bottom Navigation khusus tiap role + Grid Menu / Drawer).
   - **Label Teknis di UI End-User**: Banner `'Terautentikasi via Laravel Sanctum sebagai ...'` dan teks `'Tersimpan di database MySQL'` pada dialog sukses presensi masih terasa seperti build debug.
   - **Data Statis/Hardcode Menyesatkan**:
     - Jam operasional `'08:00 - 17:00 WIB'` tidak mengikuti `GET /api/my-schedule`.
     - Badge `'Aktif'` di kartu sapaan di-hardcode (tidak membaca `user.statusUser`).
     - Status GPS awal selalu tertulis `'Sensor GPS Aktif • Siap verifikasi geofence'` tanpa mengecek status GPS asli perangkat.
     - Suffix `'WIB'` ditempel hardcode meski memakai `.toLocal()`.
   - **Form Input Tidak Ramah Pengguna**: Input `ID Karyawan` dan `ID Summary` pada dialog Klasifikasi & Recalculate masih berupa input angka manual (rawan salah ketik ID).
   - **Loading & Error State Tidak Konsisten**: `DashboardScreen._loadInitialData()` tidak menampilkan indikator error atau tombol retry ketika server gagal dihubungi; pengguna hanya melihat `"Belum Presensi"` dan `"Kantor Belum Terdaftar"`.
   - **Empty State & Pagination**: Empty state pada 3 layar baru sudah informatif, tetapi daftar yang melebihi 15 baris (`per_page=15`) belum bisa dibuka ke halaman berikutnya.

---

## 6. Temuan GPS, Presensi, Bug, dan Warning (Dikelompokkan per Prioritas)

### Kondisi Teknis Verifikasi Langsung
- **`flutter analyze`**: `No issues found! (ran in 30.3s)` — 0 error, 0 warning, 0 lint info.
- **`flutter test`**: **17/17 tests passed** (mencakup unit test model/service dan widget test Login, Dashboard Karyawan/Admin, Presensi Pulang, Rekapitulasi, Klasifikasi, dan Evaluasi Model).
- **Konfigurasi Base URL**: Default `http://192.168.1.157:8000/api` (`ApiConfig.requestTimeout = 12 detik`), dapat diubah dari dialog di `LoginScreen`. Aplikasi dapat dikompilasi dan dijalankan.

### Daftar Temuan Berdasarkan Prioritas

#### CRITICAL
| ID | Area | Temuan | Lokasi |
|---|---|---|---|
| **C-1** | Role & RBAC | Role **`hr` belum dikenali** di Flutter; HR masuk ke Dashboard Karyawan dan kehilangan akses ke Rekap (`recalculate`), Klasifikasi (`classify`), dan Evaluasi (`evaluation`). | `dashboard_screen.dart`, `attendance_summary_screen.dart`, `classification_screen.dart` |
| **C-2** | Role & API | Role **`admin` menampilkan tombol aksi khusus HR** (`POST /attendance-summaries/recalculate` dan `POST /classifications/classify`) yang kini **ditolak HTTP 403** oleh backend. | `dashboard_screen.dart`, `attendance_summary_screen.dart`, `classification_screen.dart` |
| **C-3** | Autentikasi | `AuthService.logout()` **tidak memanggil `POST /api/logout`**; token Sanctum tetap aktif di database dan logout tidak tercatat di `activity_logs`. | `lib/services/auth_service.dart` |
| **C-4** | Autentikasi & Error | **Tidak ada penanganan global `401` / `403` (`active.user`)** & **silent failure** pada `fetchActiveWorkLocation()` / `fetchTodayAttendance()`; `HTTP 429` (`throttle:5,1` login & `30,1` HR) belum ditangani pesan ramah. | `attendance_service.dart`, `auth_service.dart` |

#### HIGH
| ID | Area | Temuan | Lokasi |
|---|---|---|---|
| **H-1** | Integrasi API | **66 dari 80 endpoint backend belum terhubung** (termasuk `GET /api/attendances` riwayat harian, `leave-requests`, `overtimes`, `my-schedule`, `profile`, `password`, `reports` + ekspor CSV/PDF, seluruh master data Admin, dan `activity-logs`). | `api_config.dart`, `services/`, `screens/` |
| **H-2** | Arsitektur Role | Belum ada pemisahan nyata **3 Dashboard/Shell** (Admin, HR, Karyawan); semua menumpuk pada 1 `DashboardScreen`. | `lib/screens/dashboard_screen.dart` |
| **H-3** | GPS & Keamanan | `LocationService` belum mendeteksi **Fake GPS (`position.isMocked`)**, fallback `getLastKnownPosition()` tidak memvalidasi usia/akurasi koordinat, dan `openAppSettings()` tidak pernah dipanggil (dead code) saat izin `deniedForever`. | `lib/services/location_service.dart`, `dashboard_screen.dart` |
| **H-4** | Konfigurasi Server | Logika `if (savedUrl.contains('192.168.') && !savedUrl.contains('192.168.1.157'))` **menimpa paksa IP Wi-Fi custom** kembali ke default setiap kali `AuthGate`/`LoginScreen` diinisialisasi. | `lib/main.dart`, `lib/screens/login_screen.dart` |
| **H-5** | Lifecycle Bug | Beberapa cabang setelah `await` pada `_handlePresensiMasuk()` & `_handlePresensiPulang()` hanya menjaga `Navigator.pop()` dengan `if (mounted)` tetapi tetap memanggil `showDialog`/`setState` tanpa `if (!mounted) return;`. | `lib/screens/dashboard_screen.dart` |

#### MEDIUM
| ID | Area | Temuan | Lokasi |
|---|---|---|---|
| **M-1** | Arsitektur | Belum ada **State Management** terpusat (Provider/Riverpod) maupun **`ApiClient` / HTTP Interceptor** terpusat untuk header, error Laravel (`message`/`errors`/`401`/`403`/`429`), dan parsing paginator. | `lib/services/` |
| **M-2** | Maintainability | `dashboard_screen.dart` monolitik (~78 KB), tidak ada folder `widgets/` & `theme/`, duplikasi palet warna di 6 file, duplikasi `_monthName()`, dan duplikasi alur check-in/check-out. | `lib/screens/` |
| **M-3** | Presensi LBS | `fetchActiveWorkLocation()` hanya mengambil **`list.first`** dari `GET /api/work-locations` (belum mendukung pemilihan lokasi jika >1 lokasi aktif). | `lib/services/attendance_service.dart` |
| **M-4** | UI/UX | Teks teknis (`Laravel Sanctum`, `database MySQL`), jam operasional hardcode (`08:00 - 17:00 WIB`), badge `'Aktif'` hardcode, status GPS awal statis, dan suffix `'WIB'` hardcode. | `dashboard_screen.dart`, `attendance_model.dart` |
| **M-5** | UX Form | Input `id_employee` pada dialog Recalculate & Classify masih ketik angka manual (belum dropdown dari `GET /api/employees`). | `attendance_summary_screen.dart`, `classification_screen.dart` |
| **M-6** | Data & Skalabilitas | Belum ada **pagination** (`page`, `last_page`) pada layar list (`attendance-summaries`, `classifications`). | `attendance_summary_screen.dart`, `classification_screen.dart` |

#### LOW
| ID | Area | Temuan | Lokasi |
|---|---|---|---|
| **L-1** | Platform Config | `applicationId` & `android:label` masih default (`com.example.presensi_prj_mobile` / `presensi_prj_mobile`); `ios/Runner/Info.plist` belum memiliki `NSLocationWhenInUseUsageDescription`; pesan izin GPS menyebut `presensi_prj_mobile`. | `AndroidManifest.xml`, `build.gradle.kts`, `Info.plist`, `location_service.dart` |
| **L-2** | Dependency | Belum ada package pendukung untuk upload lampiran izin/sakit (`file_picker`), penyimpanan & pembukaan ekspor PDF/CSV (`path_provider`, `open_filex`/`share_plus`), dan state management (`provider`). | `pubspec.yaml` |
| **L-3** | Code Hygiene | `CheckOutResult.formattedDurasi` sudah di-parse dari API namun tidak dipakai di UI (UI menghitung ulang sendiri dari `durasiJamKerja`). | `attendance_service.dart`, `dashboard_screen.dart` |

---

## 7. Fitur yang Belum Tersedia di Frontend

1. **Umum (Semua Role)**: Logout ke backend (`POST /api/logout`), Halaman Profil Lengkap (`GET /api/profile`), Ubah Password (`PUT /api/profile/password`), Kalender Hari Libur (`GET /api/holidays`), Riwayat Presensi Harian (`GET /api/attendances` + detail & filter).
2. **Khusus Karyawan**: Jadwal Kerja Pribadi (`GET /api/my-schedule` + `employee-day-offs`), Pengajuan & Status Izin/Sakit (`POST/GET /api/leave-requests` + lampiran bukti), Riwayat Lembur Pribadi (`GET /api/overtimes`).
3. **Khusus HR**: Dashboard HR, Daftar & Detail Karyawan (read-only), Monitoring Presensi Harian seluruh karyawan (filter departemen/status/tanggal), Verifikasi Izin/Sakit (`approve`/`reject`), Persetujuan Lembur (`approve`/`reject`), akses resmi ke Hitung Ulang Rekap (`recalculate`), Eksekusi Klasifikasi Gaussian NB (`classify`) dengan pemilih karyawan, Evaluasi Model (`evaluation`), serta Laporan Presensi & Klasifikasi + Ekspor CSV/PDF.
4. **Khusus Admin**: Dashboard Admin, Manajemen Akun Pengguna & Role (`users` + ubah status), CRUD Karyawan (`employees`), CRUD Departemen (`departments`), CRUD Jabatan (`positions`), CRUD Lokasi Kerja & Radius (`work-locations`), CRUD Jadwal Kerja & Shift (`work-schedules`), Penugasan Jadwal (`employee-work-schedules`), Jadwal OFF Khusus (`employee-day-offs`), Kalender Hari Libur (`holidays`), Monitoring Read-Only (Presensi, Izin/Sakit, Lembur, Rekap, Klasifikasi, Evaluasi, Laporan), serta Audit Trail (`activity-logs`).

---

## 8. Rekomendasi Arsitektur Frontend (Tanpa Membuat Ulang Project)

Pertahankan seluruh fondasi yang sudah berjalan dan lakukan refactor evolusioner ke struktur modular berikut:

```text
lib/
├── main.dart                         # Entry point & AuthGate (routing ke 3 Shell sesuai role)
├── core/
│   ├── config/api_config.dart        # Seluruh 80 endpoint & konfigurasi Base URL
│   ├── network/api_client.dart       # Wrapper HTTP terpusat (Bearer token, 401/403/422/429, multipart, download bytes, pagination)
│   ├── theme/app_theme.dart          # Palet warna, ThemeData, badge status terpusat
│   └── utils/formatters.dart         # Format tanggal Indonesia, bulan, angka nullable ('-'), durasi
├── state/
│   └── auth_controller.dart          # ChangeNotifier (Provider): state user, profile, role helper (isAdmin/isHr/isKaryawan), logout & force-logout saat 401
├── models/                           # Model domain (user, profile, employee, department, position, schedule, holiday, day_off, attendance, leave_request, overtime, summary, classification, report, activity_log)
├── services/                         # Service per domain (memakai ApiClient)
├── widgets/                          # Komponen reusable (AppCard, StatusBadge, ErrorStateView, EmptyStateView, PaginatedListView, PeriodFilterBar, PrototypeWarningBanner)
└── screens/
    ├── auth/                         # LoginScreen, ProfileScreen, ChangePasswordScreen
    ├── shells/                       # AdminShell, HrShell, KaryawanShell (navigasi terpisah per role)
    ├── admin/                        # AdminDashboardTab, UsersScreen, EmployeesScreen, DepartmentsScreen, PositionsScreen, WorkLocationsScreen, WorkSchedulesScreen, AssignmentsScreen, HolidaysScreen, DayOffsScreen, ActivityLogsScreen
    ├── hr/                           # HrDashboardTab, LeaveApprovalScreen, OvertimeApprovalScreen, ReportsScreen
    ├── karyawan/                     # KaryawanDashboardTab (presensi GPS), MyScheduleScreen, LeaveRequestFormScreen
    └── shared/                       # AttendanceHistoryScreen, AttendanceSummaryScreen, ClassificationScreen, ModelEvaluationScreen, LeaveRequestsListScreen, OvertimesListScreen
```

**Prinsip Migrasi Aman**:
- Refactor dilakukan bertahap tanpa menghapus fitur presensi GPS, model Gaussian NB, atau test yang sudah lulus.
- Penambahan package dibatasi seperlunya (`provider` untuk state management ringan; `file_picker` untuk lampiran izin/sakit; `path_provider` + `open_filex` atau `share_plus` untuk membuka hasil ekspor CSV/PDF).

---

## 9. Rencana Pengembangan Dashboard Admin, HR, dan Karyawan

### 9.1 Dashboard & Shell **Admin** (`role == 'admin'`)
- **Bottom Navigation (4 Tab)**: `Beranda` | `Master` | `Monitoring` | `Profil`
- **Beranda Admin**: Ringkasan cepat (total user/karyawan/lokasi/jadwal/aktivitas terbaru), jam real-time, akses cepat ke menu utama.
- **Tab Master (Grid Menu CRUD)**: Akun Pengguna, Karyawan, Departemen, Jabatan, Lokasi Kerja & GPS, Jadwal Kerja & Shift, Penugasan Jadwal, Jadwal OFF Khusus, Kalender Hari Libur.
- **Tab Monitoring (Read-Only)**: Presensi Harian, Pengajuan Izin/Sakit, Lembur, Rekap Bulanan (tanpa tombol `recalculate`), Hasil Klasifikasi (tanpa tombol `classify`), Evaluasi Model Prototipe, Laporan Operasional (tanpa tombol `export`), dan **Activity Logs**.
- **Pembatasan Ketat**: Tidak ada tombol Check-In/Check-Out, tidak ada tombol `recalculate`, `classify`, `approve/reject`, maupun `export`.

### 9.2 Dashboard & Shell **HR** (`role == 'hr'`)
- **Bottom Navigation (4 Tab)**: `Beranda` | `Verifikasi` | `Naïve Bayes` | `Laporan` *(+ akses Profil dari AppBar/Sheet)*
- **Beranda HR**: Ringkasan operasional harian (presensi hari ini, antrean Izin/Sakit `Menunggu`, antrean Lembur `Menunggu`, akses cepat Master Data read-only: Karyawan, Departemen, Jabatan, Jadwal, Hari Libur).
- **Tab Verifikasi**:
  - Daftar & Monitoring Presensi Harian (filter tanggal, departemen, status).
  - Verifikasi Pengajuan Izin & Sakit (`approve` / `reject` + catatan HR + preview bukti).
  - Verifikasi Lembur (`approve` dengan input `durasi_disetujui_menit` / `reject`).
- **Tab Naïve Bayes**:
  - Rekapitulasi Presensi Bulanan + tombol **Hitung Ulang Rekap (`recalculate`)** (mendukung pilih karyawan dari `GET /api/employees`).
  - Hasil & Eksekusi **Klasifikasi Gaussian Naïve Bayes (`classify`)** (Batch / 1 Karyawan+Periode / 1 Summary) lengkap dengan `skor_log_posterior`, `model_version`, `warning`, error 422/404.
  - **Evaluasi Model (`evaluation`)** — aman saat `evaluation == null`, tanpa klaim akurasi produksi.
- **Tab Laporan**: Laporan Presensi Bulanan & Laporan Klasifikasi + tombol **Ekspor CSV & PDF** (dengan penanganan `throttle:30,1`).
- **Pembatasan Ketat**: Tidak ada tombol Check-In/Check-Out dan tidak ada tombol Tambah/Edit/Hapus pada Master Data sistem.

### 9.3 Dashboard & Shell **Karyawan** (`role == 'karyawan'`)
- **Bottom Navigation (4 Tab)**: `Beranda` | `Riwayat` | `Pengajuan` | `Profil`
- **Beranda Karyawan**:
  - Kartu Sapaan (nama lengkap, departemen, jabatan dari `GET /api/profile`).
  - Kartu Status Presensi Hari Ini + **jam kerja dinamis dari `GET /api/my-schedule`** (bukan hardcode `08:00 - 17:00 WIB`).
  - Tombol **Presensi Masuk & Presensi Pulang** (GPS + anti mock-location + pemilih lokasi bila >1 lokasi aktif).
  - Kartu Informasi Lokasi (LBS) & Ringkasan Status Klasifikasi Pribadi (read-only).
- **Tab Riwayat**: Sub-tab **Presensi Harian** (`GET /api/attendances`), **Rekap Bulanan** (`GET /api/attendance-summaries`), **Lembur Pribadi** (`GET /api/overtimes`), dan **Hasil Klasifikasi Pribadi** (`GET /api/classifications`).
- **Tab Pengajuan**: Daftar status pengajuan Izin/Sakit pribadi + Form **Ajukan Izin/Sakit** (rentang tanggal, alasan, upload bukti PDF/JPG/PNG) + Info **Jadwal & Hari Libur** pribadi.
- **Tab Profil**: Profil lengkap karyawan, jadwal aktif, tombol **Ubah Password** (`PUT /api/profile/password`), dan **Logout** (`POST /api/logout`).

---

## 10. Urutan Implementasi yang Paling Aman (Bertahap & Non-Destruktif)

| Tahap | Fokus Pekerjaan | Tujuan & Pengaman Regresi |
|---|---|---|
| **Tahap 6B** | **Fondasi Core, Perbaikan Critical RBAC & Auth** | Buat `AppTheme`, `ApiClient` (penanganan `401/403/422/429`, paginator), `AuthController` (`POST /logout`, `GET /profile`, `PUT /profile/password`), perbaiki bug auto-overwrite IP, perbaiki pengenalan 3 role (`admin`, `hr`, `karyawan`), pindahkan tombol `recalculate` & `classify` ke **`role:hr`**, buka `evaluation` untuk **`admin` & `hr`**, pisahkan 3 Shell (`AdminShell`, `HrShell`, `KaryawanShell`). |
| **Tahap 6C** | **Penguatan Presensi GPS & Fitur Karyawan Lengkap** | Tambah deteksi `isMocked` GPS, `openAppSettings()` untuk `deniedForever`, `mounted` guard, pemilih multi-lokasi, integrasi `GET /my-schedule`, `GET /attendances` (Riwayat Harian), `GET/POST /leave-requests` (upload bukti), `GET /overtimes`, `GET /holidays`, dan `ProfileScreen` + ubah password. |
| **Tahap 6D** | **Modul Operasional HR** | Bangun `HrDashboard`, Monitoring Presensi Harian semua karyawan, Verifikasi Izin/Sakit (`approve`/`reject`), Verifikasi Lembur (`approve`/`reject`), peningkatan `AttendanceSummaryScreen` & `ClassificationScreen` (dropdown karyawan dari `GET /employees`, filter departemen/kelas, pagination), serta `ReportsScreen` + Ekspor CSV/PDF. |
| **Tahap 6E** | **Modul Master Data & Audit Admin** | Bangun `AdminDashboard`, CRUD `Users` (+ status), `Employees`, `Departments`, `Positions`, `WorkLocations`, `WorkSchedules`, `EmployeeWorkSchedules`, `EmployeeDayOffs`, `Holidays`, dan `ActivityLogs`. |
| **Tahap 6F** | **Pengujian Menyeluruh & Polish Produksi** | Perluas unit & widget test (matriks RBAC 3 role, kontrak API baru, error 401/403/422/429, Gaussian NB null-safety), hapus teks debug, rapikan label Android/iOS, dan lakukan uji integrasi langsung terhadap backend Laravel + MySQL. |

---

**Audit Tahap 6A selesai.** Tidak ada perubahan kode yang dilakukan. Menunggu persetujuan Anda untuk melangkah ke **Tahap 6B**.
