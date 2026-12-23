# TAHAP 6F.1 — FINAL AUDIT (PRE-E2E & RELEASE PREPARATION)

- **Proyek**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)
- **Tanggal Audit**: 22 Desember 2026
- **Cakupan**: Audit read-only menyeluruh terhadap konfigurasi, keamanan, izin Android, GPS, upload file, sesi/token, logout, error handling, RBAC, dan navigasi 3 role (tanpa mengubah kode/konfigurasi maupun backend Laravel).
- **Status E2E Sebenarnya**: **BELUM DIJALANKAN** — Seluruh pengujian otomatis saat ini masih menggunakan `MockClient` (`149/149 PASS`). Pengujian live Laravel API (6F.2–6F.4) dan perangkat Android fisik (6F.5) akan dijalankan pada fase berikutnya setelah audit ini disetujui.

---

## 1. Verifikasi Baseline Teknis (Tahap 6A–6E.8)

| Pemeriksaan | Perintah | Hasil | Bukti |
| --- | --- | --- | --- |
| Code Formatting | `dart format --output=none --set-exit-if-changed lib test` | **PASS** | `Formatted 106 files (0 changed)` |
| Static Analysis | `flutter analyze` | **PASS** | `No issues found!` |
| Automated Unit & Widget Tests | `flutter test` | **PASS** (`MockClient`) | `149/149 All tests passed!` |
| Sensitive Log Scan | Scan `print(` / `debugPrint(` di `lib/` | **PASS** | `0` pemanggilan `print`/`debugPrint` ditemukan di `lib/` |
| Placeholder Scan | Scan `stageBadge` di seluruh shell | **PASS** | `0` menu placeholder tersisa pada `AdminShell`, `HrShell`, dan `KaryawanShell` |

---

## 2. Hasil Audit per Aspek

### 2.1 Konfigurasi API Base URL & Environment (Development vs Release)
- **Kondisi Aktual**:
  - `lib/core/config/api_config.dart`: `defaultBaseUrl` masih hardcoded ke IP LAN development `http://192.168.1.157:8000/api`.
  - Belum tersedia pemisahan environment compile-time (misal `const String.fromEnvironment('API_BASE_URL', defaultValue: ...)`).
  - `lib/screens/login_screen.dart` menampilkan tombol pengaturan server dan preset LAN/Emulator (`192.168.1.157`, `127.0.0.1`, `10.0.2.2`) yang bermanfaat untuk pengujian lokal/sidang, namun belum dibedakan perilakunya untuk build production.
  - Custom Base URL disimpan aman di `FlutterSecureStorage` (`custom_base_url`) dan tidak menimpa IP pilihan pengguna saat startup (`AuthController.loadSavedBaseUrl()`).
- **Status**: **PERLU KONFIRMASI / PERBAIKAN SEBELUM RELEASE (6F.7)**
- **Rekomendasi**:
  - Gunakan `String.fromEnvironment('API_BASE_URL', defaultValue: ...)` agar URL server release/production dapat diinjeksi saat `flutter build apk --release --dart-define=API_BASE_URL=...` tanpa mengubah kode sumber.
  - Konfirmasikan target server final untuk APK release (apakah tetap server LAN lokal untuk demo Tugas Akhir atau domain HTTPS production).

### 2.2 Konfigurasi Android Build & Release (`android/app/build.gradle.kts`, `pubspec.yaml`, `AndroidManifest.xml`)
- **Kondisi Aktual**:
  - `applicationId` & `namespace`: masih template default `com.example.presensi_prj_mobile`.
  - `buildTypes.release.signingConfig`: masih menggunakan **`signingConfigs.getByName("debug")`** (belum ada release keystore).
  - `android:label`: masih `"presensi_prj_mobile"` (belum nama aplikasi tampil seperti `"Presensi PRJ"`).
  - `android:usesCleartextTraffic="true"` terpasang di `android/app/src/main/AndroidManifest.xml` (aktif juga pada build release).
  - `pubspec.yaml`: `version: 1.0.0+1`, `description: "A new Flutter project."`.
- **Status**: **BLOCKER UNTUK RELEASE APK PRODUCTION (6F.7)**
- **Rekomendasi**:
  - Ganti `applicationId` ke ID unik perusahaan/aplikasi (misal `id.co.primaramajaya.presensi` atau sesuai persetujuan) serta perbarui `android:label` sebelum Fase 6F.7.
  - Siapkan release signing keystore (`key.properties` + file `.jks` di luar git) sebelum build APK release.
  - Jika server final menggunakan HTTPS, ubah `usesCleartextTraffic="false"` (atau gunakan `network_security_config.xml` untuk membatasi cleartext hanya ke IP LAN lokal bila diperlukan untuk demo lokal).

### 2.3 Android Permissions (`android/app/src/main/AndroidManifest.xml`)
- **Kondisi Aktual**:
  - Permission terdaftar: `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`.
  - Tidak ada permission berlebihan (tidak meminta `ACCESS_BACKGROUND_LOCATION`, `CAMERA`, atau `READ_EXTERNAL_STORAGE` legacy).
  - `android/app/src/debug/AndroidManifest.xml` hanya menambahkan `INTERNET`.
- **Status**: **PASS** (minimal dan sesuai prinsip least privilege).

### 2.4 GPS & Location Permission (`lib/services/location_service.dart`)
- **Kondisi Aktual**:
  - Memeriksa `Geolocator.isLocationServiceEnabled()` → `GpsFailureType.serviceDisabled` + `openLocationSettings()`.
  - Memeriksa dan meminta izin via `checkPermission()` / `requestPermission()` → menangani `denied` dan `deniedForever` + `openAppSettings()`.
  - Mendeteksi Fake GPS (`position.isMocked` → `mockLocationDetected`).
  - Memvalidasi akurasi koordinat (`accuracy <= 100.0` meter) dan usia fallback `getLastKnownPosition()` (`<= 2 menit` + toleransi clock skew 2 menit).
  - Timeout GPS `15 detik`.
- **Status**: **PASS (Unit Test) — WAJIB UJI FISIK (6F.5)**
- **Catatan Uji Fisik**: Perlu diverifikasi pada perangkat Android fisik untuk kondisi indoor (akurasi > 100 m), GPS dimatikan, izin ditolak permanen, dan simulasi Mock Location.

### 2.5 File Upload & File Export (`leave_request_service.dart`, `leave_request_form_screen.dart`, `report_service.dart`)
- **Kondisi Aktual**:
  - Upload lampiran izin/sakit (`POST /api/leave-requests`) menggunakan `ApiClient.postMultipart` (timeout `25 detik`) dengan nama field persis `lampiran`, validasi ekstensi (`pdf`, `jpg`, `jpeg`, `png`), dan batas ukuran `2 MB` (`2048 KB`).
  - Memilih file menggunakan `FilePicker.pickFile` (`file_picker: ^13.6.3`) + `picked.readAsBytes()`.
  - Ekspor laporan HR (`CSV`/`PDF`) menggunakan `ApiClient.downloadBytes` (timeout `30 detik`) dan `FilePicker.saveFile(bytes: ...)`.
- **Temuan (MEDIUM)**:
  - `http.MultipartFile.fromBytes('lampiran', attachment.bytes, filename: attachment.fileName)` tidak menetapkan `contentType` eksplisit (default `application/octet-stream`).
  - Perilaku `FilePicker.pickFile` dan `FilePicker.saveFile` pada Android 13–15 (Scoped Storage) belum diverifikasi langsung di perangkat fisik.
- **Rekomendasi**: Uji upload nyata (`PDF`, `JPG`, `PNG`) ke Laravel live pada Fase 6F.2/6F.4 dan di perangkat fisik pada Fase 6F.5; tambahkan `MediaType` eksplisit di Fase 6F.6 bila Laravel menolak MIME `application/octet-stream`.

### 2.6 Session, Token Management & Logout (`token_storage_service.dart`, `auth_controller.dart`, `auth_service.dart`)
- **Kondisi Aktual**:
  - Penyimpanan token menggunakan `FlutterSecureStorage` (`AndroidOptions(resetOnError: true)`).
  - Login (`POST /api/login`) menyimpan token Sanctum, memuat `user` + memperkaya profil via `GET /api/profile`.
  - Startup (`AuthController.initialize()`) membedakan `noToken`, `valid`, `invalidSession` (HTTP `401` atau `403` akun tidak aktif → hapus token lokal), dan `offline`/`serverError` → masuk `OfflineSessionScreen` **tanpa menghapus token lokal**.
  - Logout resmi memanggil `POST /api/logout` untuk mencabut token di server, lalu selalu menghapus token lokal pada blok `finally`.
  - `ApiClient.onUnauthorized` terhubung ke `AuthController.handleUnauthorized`, sehingga setiap HTTP `401` atau `403` akun nonaktif saat sesi berjalan otomatis memicu force logout.
- **Status**: **PASS (MockClient) — WAJIB UJI LIVE (6F.2)**

### 2.7 Error Handling (`lib/core/network/api_client.dart`)
- **Kondisi Aktual**:
  - Terpusat pada `ApiClient` untuk seluruh service (tidak ada HTTP client duplikat).
  - Menangani HTTP `401`, `403`, `404`, `422` (parsing `fieldErrors`, `missingFeatures`, `rejectedItems`), `429` (rate limit), `500+`, `SocketException` (offline), `TimeoutException` (`12s` default / `25s` upload / `30s` download), `ClientException`, serta JSON `parseError`.
- **Status**: **PASS (MockClient) — WAJIB UJI LIVE (6F.2)**

### 2.8 RBAC & Navigasi 3 Role (`main.dart`, `admin_shell.dart`, `hr_shell.dart`, `karyawan_shell.dart`)
- **Kondisi Aktual**:
  - `AuthGate` melakukan routing eksplisit berdasarkan `user.appRole`:
    - `AppRole.admin` → `AdminShell` (5 tab: `Beranda`, `Master`, `Operasional`, `Monitoring`, `Profil`) — 10 modul Admin aktif + monitoring read-only, tanpa tombol presensi, tanpa recalculate/classify/ekspor.
    - `AppRole.hr` → `HrShell` (4 tab: `Beranda`, `Verifikasi`, `Naïve Bayes`, `Laporan` + modal Profil/Ubah Password/Logout) — monitoring harian, verifikasi izin/sakit, persetujuan lembur, rekap & recalculate, klasifikasi Naïve Bayes & evaluasi model, laporan & ekspor CSV/PDF, tanpa tombol presensi.
    - `AppRole.karyawan` → `KaryawanShell` (4 tab: `Beranda`, `Riwayat`, `Pengajuan`, `Profil`) — presensi GPS multi-lokasi, riwayat presensi/lembur/rekap/klasifikasi pribadi, pengajuan izin/sakit + lampiran, jadwal kerja & hari libur pribadi, profil & ubah password.
    - `AppRole.unknown` → `AccessDeniedScreen` (tidak pernah fallback ke karyawan).
  - Seluruh layar CRUD & audit Admin dibungkus `AdminGuardScaffold`.
- **Status**: **PASS (MockClient) — WAJIB UJI E2E PER ROLE (6F.3)**

---

## 3. Ringkasan Temuan & Prioritas

| ID | Prioritas | Area | Temuan | Fase Penanganan |
| --- | --- | --- | --- | --- |
| F-01 | **Critical** | Release Build | `applicationId` masih `com.example.presensi_prj_mobile` dan `signingConfig` release masih memakai kunci `debug`. | Fase 6F.7 |
| F-02 | **High** | Environment & Security | `ApiConfig.defaultBaseUrl` masih hardcoded IP LAN `192.168.1.157:8000` (belum `--dart-define`) dan `usesCleartextTraffic="true"` aktif global di manifest utama. | Fase 6F.6 / 6F.7 |
| F-03 | **High** | App Identity | `android:label` di `AndroidManifest.xml` masih `"presensi_prj_mobile"` (bukan nama aplikasi ramah pengguna). | Fase 6F.7 |
| F-04 | **Medium** | Multipart Upload | `MultipartFile.fromBytes` belum menyetel `contentType` eksplisit; perlu diuji terhadap validasi `mimes` Laravel live. | Verifikasi 6F.2/6F.4, fix 6F.6 bila perlu |
| F-05 | **Medium** | Scoped Storage | `FilePicker.pickFile` & `FilePicker.saveFile` (`file_picker: ^13.6.3`) belum diverifikasi di perangkat Android fisik (Android 13–15). | Fase 6F.5 |
| F-06 | **Low** | Cleanup | `pubspec.yaml` masih berisi deskripsi template default dan `login_screen.dart` memakai re-export `../config/api_config.dart`. | Opsional 6F.6 |

---

## 4. Kesiapan Menuju Fase 6F.2 (Live API Integration)

Aplikasi Flutter secara arsitektural, fungsional, dan pengujian unit/widget (`149/149 PASS`, `0 analyze issues`) **SIAP** memasuki **FASE 6F.2 — LIVE API INTEGRATION** tanpa perlu mengubah backend Laravel terlebih dahulu.

### Keputusan / Informasi yang Dibutuhkan Sebelum Lanjut
1. **Konfirmasi lanjut ke Fase 6F.2**: Pastikan server Laravel (`C:\NewLaragon\laragonFresh\www\presensi-prj-api`) dan MySQL (`presensi_prj`) siap diakses, serta informasikan URL/IP aktif yang digunakan saat ini (misal `http://127.0.0.1:8000/api` atau `http://192.168.1.157:8000/api`).
2. **Untuk persiapan Fase 6F.7 nanti** (belum diubah sekarang): Konfirmasikan target `applicationId`, nama tampil aplikasi (`android:label`), serta apakah APK release akan mengarah ke server LAN lokal atau server HTTPS production.

---

*Fase 6F.1 selesai. Tidak ada file kode, konfigurasi, maupun database yang diubah pada fase ini.*
