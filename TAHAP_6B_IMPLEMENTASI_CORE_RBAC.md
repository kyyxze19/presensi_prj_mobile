# TAHAP 6B — LAPORAN IMPLEMENTASI CORE ARCHITECTURE, AUTHENTICATION & RBAC 3 ROLE

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Backend Acuan**: Laravel 12 — `presensi-prj-api` (Tahap 1–5.1, 80 API routes, 3 role: `admin`, `hr`, `karyawan`)  
**Backup Pra-Refactoring**: Tersimpan di `scratch/backup_pre_tahap_6b.zip` (`lib/`, `test/`, `pubspec.yaml` — 65.802 bytes)  
**Dependency Ditambahkan**: `provider: ^6.1.2` (`provider 6.1.6` terpasang via `flutter pub get`)

---

## 1. Struktur File Baru

```text
lib/
├── core/
│   ├── config/
│   │   └── api_config.dart                  # Konfigurasi canonical Base URL & daftar endpoint backend 80-route
│   ├── network/
│   │   └── api_client.dart                  # HTTP Client terpusat (GET/POST/PUT/PATCH/DELETE/Multipart/DownloadBytes, 401/403/422/429/500, offline, paginator)
│   ├── theme/
│   │   └── app_theme.dart                   # Palet warna & Material 3 ThemeData terpusat (Navy #0D1B2A, Gold #D4AF37, Light Gray #F4F6F9, White #FFFFFF)
│   └── utils/
│       └── formatters.dart                  # Helper format tanggal Indonesia, bulan, jam, sapaan, & nilai nullable
├── state/
│   └── auth_controller.dart                 # State management autentikasi & RBAC berbasis Provider (ChangeNotifier)
├── widgets/
│   ├── placeholder_tab_view.dart            # Komponen tab placeholder terstruktur untuk modul Tahap 6C–6E
│   └── profile_panel_view.dart              # Komponen panel profil & logout resmi reusable lintas Shell
└── screens/
    ├── auth/
    │   ├── access_denied_screen.dart        # Layar penolakan eksplisit jika role tidak dikenal (tidak fallback ke karyawan)
    │   └── offline_session_screen.dart      # Layar khusus saat startup offline dengan token tersimpan (token TIDAK dihapus)
    ├── shells/
    │   ├── admin_shell.dart                 # Shell navigasi khusus Admin (Beranda | Master | Monitoring | Profil)
    │   ├── hr_shell.dart                    # Shell navigasi khusus HR (Beranda | Verifikasi | Naïve Bayes | Laporan)
    │   └── karyawan_shell.dart              # Shell navigasi khusus Karyawan (Beranda | Riwayat | Pengajuan | Profil)
    ├── admin/admin_screens.dart             # Barrel struktur modul Admin (Tahap 6E)
    ├── hr/hr_screens.dart                   # Barrel struktur modul HR (Tahap 6D)
    ├── karyawan/karyawan_screens.dart       # Barrel struktur modul Karyawan (Tahap 6C)
    └── shared/shared_screens.dart           # Barrel layar bersama (Rekap, Klasifikasi, Evaluasi)
```

---

## 2. File yang Diubah

| File | Ringkasan Perubahan |
|---|---|
| `pubspec.yaml` | Menambahkan dependency `provider: ^6.1.2`. |
| `lib/config/api_config.dart` | Diubah menjadi re-export ke `../core/config/api_config.dart` agar 100% import lama tetap berjalan. |
| `lib/models/user_model.dart` | Menambahkan `AppRole` (`admin`, `hr`, `karyawan`, `unknown`), helper eksplisit `isAdmin`, `isHr`, `isKaryawan`, `hasKnownRole`, `fromProfileResponse()`, `mergeProfile()`, serta field profil opsional dari `GET /api/profile`. Menghapus fallback `role ?? 'karyawan'`. |
| `lib/services/auth_service.dart` | Migrasi ke `ApiClient`; `logout()` kini memanggil **`POST /api/logout`** sebelum menghapus token lokal; `checkSession()` membedakan `invalidSession` (401/403 nonaktif → hapus token) vs `offline`/`serverError` (**token dipertahankan**); menambah `fetchDetailedProfile()` (`GET /api/profile`) dan penanganan **HTTP 429**. |
| `lib/services/attendance_service.dart` | Migrasi ke `ApiClient`; menambah `fetchActiveWorkLocationResult()`, `fetchTodayAttendanceResult()`, `lastLocationError`, dan `lastAttendanceError` untuk menghilangkan silent failure sambil mempertahankan kompatibilitas penuh caller/test lama. |
| `lib/services/attendance_summary_service.dart` | Migrasi ke `ApiClient`; menambah dukungan `idDepartment`, `page`, `PaginatedMeta`, `isForbidden` (403), dan `isRateLimited` (429). |
| `lib/services/classification_service.dart` | Migrasi ke `ApiClient`; menambah dukungan `idDepartment`, `kelasPrediksi`, `page`, `PaginatedMeta`, `isForbidden` (403), `isRateLimited` (429), serta parsing `missing_features` & `rejected`. |
| `lib/screens/login_screen.dart` | **Memperbaiki bug auto-overwrite IP `192.168.*`**; menambahkan dukungan injection `authService`, `tokenStorage`, dan `initialNotice`. |
| `lib/screens/dashboard_screen.dart` | Menambahkan `embeddedInShell` untuk `KaryawanShell`, memperbaiki seluruh **`if (!mounted) return;`** guard setelah operasi `await`, menampilkan banner error + tombol **Coba Lagi** bila fetch awal gagal (anti silent failure), memisahkan panel eksplisit `isAdmin` / `isHr` / `isKaryawan`, dan memperbarui akses `Evaluasi Model` untuk `admin` & `hr`. |
| `lib/screens/attendance_summary_screen.dart` | **Perbaikan RBAC**: tombol **Hitung Ulang Rekap** (`recalculate`) & **Klasifikasi Summary Ini** kini HANYA tampil untuk **`role: hr`** (`_canRecalculate => widget.user.isHr`). Kartu Presensi Hari Ini hanya untuk `karyawan`. Menangani judul/pesan **HTTP 403** secara eksplisit. |
| `lib/screens/classification_screen.dart` | **Perbaikan RBAC**: tombol **Jalankan Klasifikasi** (`classify`) kini HANYA tampil untuk **`role: hr`** (`_canClassify => widget.user.isHr`), sedangkan **Evaluasi Model** tampil untuk **`admin` & `hr`** (`_canViewEvaluation`). Menangani **HTTP 403** & **HTTP 429** secara eksplisit. |
| `lib/screens/model_evaluation_screen.dart` | Menyesuaikan judul AppBar menjadi `Evaluasi Model` (karena diakses bersama oleh Admin & HR). |
| `lib/main.dart` | Mengintegrasikan `ChangeNotifierProvider<AuthController>`, `AppTheme.lightTheme`, serta routing RBAC eksplisit 3 Shell (`AdminShell`, `HrShell`, `KaryawanShell`), `AccessDeniedScreen`, dan `OfflineSessionScreen`. |
| `test/widget_test.dart` | Mempertahankan seluruh 17 test lama (menyesuaikan 1 label tombol pada test Admin menjadi `Monitoring Rekap` sesuai RBAC baru) + menambahkan **10 test baru** (total **27 test**). |

---

## 3. Penjelasan Arsitektur Baru

```text
PresensiApp (ChangeNotifierProvider<AuthController> + AppTheme.lightTheme)
 └── AuthGate
      ├── AuthStatus.checking          ──▶ Splash Screen
      ├── AuthStatus.offlineWithToken  ──▶ OfflineSessionScreen (token lokal tetap aman)
      ├── AuthStatus.unauthenticated   ──▶ LoginScreen (tampilkan sessionNotice bila ada)
      └── AuthStatus.authenticated
           ├── AppRole.admin           ──▶ AdminShell (Beranda | Master | Monitoring | Profil)
           ├── AppRole.hr              ──▶ HrShell (Beranda | Verifikasi | Naïve Bayes | Laporan)
           ├── AppRole.karyawan        ──▶ KaryawanShell (Beranda [DashboardScreen GPS] | Riwayat | Pengajuan | Profil)
           └── AppRole.unknown         ──▶ AccessDeniedScreen (tolak masuk dashboard)
```

Seluruh service (`AttendanceService`, `AttendanceSummaryService`, `ClassificationService`) menerima instance `ApiClient` yang sama dari `AuthController`, sehingga setiap error **HTTP 401** (atau **HTTP 403 akun nonaktif**) dari layar mana pun secara otomatis memicu `AuthController.handleUnauthorized()` (force logout + pesan alasan sesi berakhir).

---

## 4. Implementasi `ApiClient`

File: `lib/core/network/api_client.dart`

- **Method HTTP lengkap**: `get()`, `post()`, `put()`, `patch()`, `delete()`, `postMultipart()` (untuk unggah lampiran bukti izin/sakit di Tahap 6C), dan `downloadBytes()` (untuk unduh ekspor laporan CSV/PDF di Tahap 6D).
- **Otentikasi & Base URL**: menyisipkan `Authorization: Bearer <token>` dari `TokenStorageService` dan membangun URL dinamis dari `ApiConfig.baseUrl`.
- **Keamanan**: tidak pernah mencetak password, token, maupun body sensitif ke konsol.
- **Penanganan Status HTTP & Error**:
  - `401 Unauthorized` → `ApiErrorType.unauthorized` + memicu callback global `onUnauthorized` (force logout).
  - `403 Forbidden` → `ApiErrorType.forbidden` (mempertahankan pesan backend; jika akun nonaktif, memicu `onUnauthorized`).
  - `422 Unprocessable Entity` → `ApiErrorType.validation` + parsing `message`, `fieldErrors` (`errors`), `missingFeatures`, dan `rejectedItems`.
  - `429 Too Many Requests` → `ApiErrorType.rateLimited` + pesan ramah membaca header `Retry-After`.
  - `500+` → `ApiErrorType.serverError`.
  - `SocketException` / `ClientException` / `TimeoutException` → `ApiErrorType.networkOffline` / `ApiErrorType.timeout` (**tidak pernah menghapus token**).
- **Pagination**: `ApiResponse.extractList()` dan `ApiResponse.extractPaginationMeta()` (`PaginatedMeta`: `currentPage`, `lastPage`, `perPage`, `total`).

---

## 5. Implementasi `AuthController`

File: `lib/state/auth_controller.dart`

- Berbasis `ChangeNotifier` (Provider) dengan 4 status eksplisit (`checking`, `authenticated`, `unauthenticated`, `offlineWithToken`).
- **Startup (`initialize()`)**:
  1. Memuat `custom_base_url` dari `TokenStorageService` **tanpa menimpa IP custom `192.168.*`**.
  2. Memvalidasi token melalui `GET /api/user` dan memperkaya profil dari `GET /api/profile`.
  3. Jika server tidak terjangkau (`offline` / `serverError`), token **tidak dihapus** dan UI menampilkan `OfflineSessionScreen` dengan tombol **Coba Hubungkan Ulang**, **Ubah Alamat Server API**, dan **Keluar**.
- **Logout (`logout()`)**: memanggil **`POST /api/logout`** untuk mencabut token Sanctum di server dan mencatat `activity_logs`, lalu selalu menghapus token lokal dalam blok `finally`.
- **Force Logout (`handleUnauthorized()`)**: terhubung ke `ApiClient.onUnauthorized`, menghapus token lokal, memindahkan state ke `unauthenticated`, dan menyiapkan pesan `sessionNotice` di `LoginScreen`.

---

## 6. Matriks RBAC yang Diterapkan

| Aksi / Akses | `admin` | `hr` | `karyawan` | Role Tidak Dikenal |
|---|:---:|:---:|:---:|:---:|
| Shell Tujuan | `AdminShell` | `HrShell` | `KaryawanShell` | `AccessDeniedScreen` |
| Presensi Masuk & Pulang (GPS) | Tidak | Tidak | **Ya** | Tidak |
| Lihat Rekapitulasi Presensi | **Ya (Read-Only)** | **Ya (Full)** | **Ya (Pribadi)** | Tidak |
| Tombol Hitung Ulang (`POST /recalculate`) | **Tidak** (403 juga ditangani) | **Ya** | Tidak | Tidak |
| Lihat Hasil Klasifikasi Naïve Bayes | **Ya (Read-Only)** | **Ya (Full)** | **Ya (Pribadi)** | Tidak |
| Tombol Jalankan Klasifikasi (`POST /classify`) | **Tidak** (403 juga ditangani) | **Ya** | Tidak | Tidak |
| Halaman Evaluasi Model (`GET /evaluation`) | **Ya** | **Ya** | Tidak | Tidak |
| Logout (`POST /api/logout`) | **Ya** | **Ya** | **Ya** | **Ya** |

---

## 7. Implementasi Tiga Shell

1. **`AdminShell`** (`lib/screens/shells/admin_shell.dart`):
   - Bottom navigation 4 tab: **Beranda**, **Master**, **Monitoring**, **Profil**.
   - **Beranda**: Panel Administrator, jam real-time, info lokasi geofence aktif (dengan error handling anti silent failure), dan akses cepat monitoring read-only.
   - **Master**: Placeholder terstruktur modul CRUD Admin Tahap 6E (Users, Karyawan, Departemen/Jabatan, Lokasi Kerja, Jadwal/Shift/OFF/Hari Libur).
   - **Monitoring**: Akses langsung read-only ke `AttendanceSummaryScreen`, `ClassificationScreen`, dan `ModelEvaluationScreen` + placeholder Activity Logs.
   - **Profil**: `ProfilePanelView` + tombol Logout resmi.
2. **`HrShell`** (`lib/screens/shells/hr_shell.dart`):
   - Bottom navigation 4 tab: **Beranda**, **Verifikasi**, **Naïve Bayes**, **Laporan** (+ tombol Profil/Logout di AppBar).
   - **Beranda**: Panel Human Resources + akses cepat ke Rekap & Hitung Ulang, Klasifikasi Naïve Bayes, dan Evaluasi Model.
   - **Verifikasi**: Placeholder Monitoring Presensi Harian, Verifikasi Izin/Sakit, & Persetujuan Lembur (Tahap 6D).
   - **Naïve Bayes**: Hub aktif membuka `AttendanceSummaryScreen` (dengan tombol **Hitung Ulang** & **Klasifikasi Summary Ini**), `ClassificationScreen` (dengan tombol **Jalankan Klasifikasi**), dan `ModelEvaluationScreen`.
   - **Laporan**: Placeholder Laporan Presensi, Laporan Klasifikasi, & Ekspor CSV/PDF (Tahap 6D).
3. **`KaryawanShell`** (`lib/screens/shells/karyawan_shell.dart`):
   - Bottom navigation 4 tab: **Beranda**, **Riwayat**, **Pengajuan**, **Profil**.
   - **Beranda**: Menanamkan `DashboardScreen(embeddedInShell: true)` sehingga seluruh fitur Presensi Masuk/Pulang GPS, validasi radius, status hari ini, dan dialog hasil tetap bekerja 100% utuh.
   - **Riwayat**: Akses langsung ke `AttendanceSummaryScreen` (dengan kartu Presensi Hari Ini) & `ClassificationScreen` pribadi + placeholder Riwayat Harian & Lembur (Tahap 6C).
   - **Pengajuan**: Placeholder Izin/Sakit & Jadwal Kerja Pribadi (Tahap 6C).
   - **Profil**: `ProfilePanelView` + tombol Logout resmi.

---

## 8. Hasil `flutter analyze`

```text
Analyzing presensi_prj_mobile...
No issues found! (ran in 7.7s)
```

---

## 9. Hasil `flutter test`

Seluruh **27 dari 27 test LULUS (`All tests passed!`)**:

- **17 test existing (regresi 100% lulus)**:
  - Login UI, Dashboard Karyawan, deserialisasi `UserModel`, `WorkLocationModel`, `AttendanceModel`, alur lengkap Presensi Pulang + layar `320x640`, `AttendanceSummaryModel` null-safety & turunan `periode` dari `tanggal_mulai`, `ClassificationResultModel` & batch `rejected`, `EvaluationResponseModel` (`evaluation == null`), `ClassificationService` payload & error 422/404, `AttendanceSummaryService` `bulan`/`tahun`, `AttendanceSummaryScreen`, `ModelEvaluationScreen`, `ClassificationScreen`, dan Dashboard Admin read-only.
- **10 test baru Tahap 6B (seluruhnya lulus)**:
  1. `UserModel` helper RBAC eksplisit (`isAdmin`, `isHr`, `isKaryawan`, `unknown` tanpa fallback ke karyawan).
  2. Routing `AuthGate` untuk **Admin** → membuka `AdminShell` tanpa tombol Presensi & Recalculate.
  3. Routing `AuthGate` untuk **HR** → membuka `HrShell` dengan akses Naïve Bayes & tanpa tombol Presensi.
  4. Routing `AuthGate` untuk **Karyawan** → membuka `KaryawanShell` dengan Presensi GPS.
  5. Routing `AuthGate` untuk **role tidak dikenal** → membuka `AccessDeniedScreen`.
  6. Verifikasi RBAC tombol pada `AttendanceSummaryScreen` & `ClassificationScreen` (`Hitung Ulang` & `Jalankan Klasifikasi` hanya di HR; `Evaluasi Model` di Admin & HR).
  7. `Logout` memanggil **`POST /api/logout`** dengan Bearer token dan menghapus token lokal.
  8. `ApiClient` menangani **HTTP 401** (force logout + hapus token), **HTTP 403**, **HTTP 422**, dan **HTTP 429** (`Retry-After`).
  9. **Custom Base URL `192.168.x.x`** tidak tertimpa oleh `defaultBaseUrl`.
  10. **Offline saat startup** tidak menghapus token lokal dan menampilkan `OfflineSessionScreen`.

---

## 10. Bukti Tampilan Tiga Role (Terverifikasi Widget Test)

Karena eksekusi dilakukan pada lingkungan CLI/headless tanpa emulator Android aktif yang terhubung, bukti tampilan 3 role diverifikasi secara otomatis melalui widget test rendering penuh pada `AuthGate`:

- **Admin (`AdminShell`)**: Terverifikasi merender AppBar `Beranda Admin`, badge `PANEL ADMINISTRATOR`, tab `Beranda | Master | Monitoring | Profil`, kartu Lokasi Geofence, dan tombol monitoring read-only (`Rekap Presensi`, `Hasil Klasifikasi`, `Evaluasi Model`) — terverifikasi `Presensi Masuk` & `Rekap & Hitung Ulang` tidak ada di widget tree.
- **HR (`HrShell`)**: Terverifikasi merender AppBar `Beranda HR`, badge `PANEL HUMAN RESOURCES (HR)`, tab `Beranda | Verifikasi | Naïve Bayes | Laporan`, serta tombol operasional aktif (`Rekap & Hitung Ulang`, `Klasifikasi Naïve Bayes`, `Evaluasi Model`) — terverifikasi `Presensi Masuk` & `Presensi Pulang` tidak ada di widget tree.
- **Karyawan (`KaryawanShell`)**: Terverifikasi merender tab `Beranda | Riwayat | Pengajuan | Profil`, kartu Status Presensi Hari Ini, tombol `Presensi Masuk` & `Presensi Pulang`, kartu LBS, dan kartu Naïve Bayes pribadi.
- **Role Tidak Dikenal (`AccessDeniedScreen`)**: Terverifikasi merender halaman `Role Tidak Dikenal` dengan tombol Logout dan tidak merender satu pun dari ketiga Shell.

*(Anda dapat langsung mengambil screenshot perangkat fisik dengan menjalankan `flutter run` dan login berturut-turut menggunakan akun `admin`, `hr`, dan `karyawan`.)*

---

## 11. Bug / Item Lanjutan yang Belum Selesai (Sesuai Cakupan Tahap 6C–6E)

1. **Keamanan GPS Lanjutan (`Tahap 6C`)**: Deteksi mock location (`position.isMocked`), validasi usia/akurasi koordinat pada fallback `getLastKnownPosition()`, pemanggilan `openAppSettings()` saat izin `deniedForever`, serta pemilih multi-lokasi bila terdapat >1 kantor aktif.
2. **Modul Bisnis Lengkap per Role**:
   - **Tahap 6C (Karyawan)**: Riwayat Presensi Harian (`GET /attendances`), Jadwal Kerja Pribadi (`GET /my-schedule`), Pengajuan Izin/Sakit (`POST /leave-requests` + multipart lampiran), Lembur Pribadi (`GET /overtimes`), Hari Libur (`GET /holidays`), & Ubah Password (`PUT /profile/password`).
   - **Tahap 6D (HR)**: Monitoring Presensi Harian semua karyawan, Verifikasi Izin/Sakit (`approve`/`reject`), Persetujuan Lembur (`approve`/`reject`), pemilih dropdown karyawan pada Rekap & Klasifikasi (`GET /employees`), pagination, & Laporan + Ekspor CSV/PDF.
   - **Tahap 6E (Admin)**: CRUD `Users`, `Employees`, `Departments`, `Positions`, `WorkLocations`, `WorkSchedules`, `EmployeeWorkSchedules`, `EmployeeDayOffs`, `Holidays`, & `ActivityLogs`.
3. **Housekeeping UI Produksi (`Tahap 6F`)**: Penghapusan banner teks debug (`Laravel Sanctum`, `database MySQL`), pembaruan `applicationId` / `android:label`, dan penambahan `NSLocationWhenInUseUsageDescription` pada iOS `Info.plist`.

---

**Tahap 6B selesai dan teruji.** Menunggu review dan persetujuan Anda sebelum melanjutkan ke **Tahap 6C**.
