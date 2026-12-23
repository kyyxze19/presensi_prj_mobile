# LAPORAN FULL MOBILE UI REDESIGN — PRESENSI PRJ
## Modern Enterprise Clean UI Design System

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Konsep Desain**: Modern Enterprise Clean UI (Material 3)  
**Cakupan**: Frontend Flutter ONLY — seluruh 3 role (`admin`, `hr`, `karyawan`), halaman Auth, dan halaman Shared  
**Status Verifikasi Otomatis**: `dart format` **PASS** · `flutter analyze` **0 issues** · `flutter test` **149/149 PASS**

---

## 1. Ringkasan Eksekutif

Redesign menyeluruh aplikasi mobile **Sistem Presensi Karyawan PT Prima Rama Jaya** telah selesai dilaksanakan dari Tahap 1 hingga Tahap 7 dengan sistem desain **Modern Enterprise Clean UI**. Seluruh tampilan lama berbasis palet Navy gelap (`#0D1B2A` / `#1B263B`) dan Gold (`#D4AF37`) telah dimigrasikan secara konsisten ke palet korporat modern berbasis permukaan putih bersih (`#FFFFFF`), latar abu-abu lembut (`#F8FAFC`), border tipis (`#E2E8F0`), dan aksen biru enterprise (`#2563EB` / `#1D4ED8`).

Hasil audit akhir menunjukkan **0 warna hardcoded legacy Navy/Gold** tersisa di seluruh direktori `lib/`, serta **100% logika bisnis, kontrak API Laravel, autentikasi Sanctum, RBAC 3 role, GPS/LBS geofencing, anti-Fake GPS, upload lampiran multipart, dan Gaussian Naïve Bayes (5 fitur, `prototype-1.0`) dipertahankan utuh** tanpa modifikasi backend ataupun database MySQL.

---

## 2. Design System & Token Terpusat

### A. Palet Warna (`lib/core/theme/app_tokens.dart`)

| Token | Nilai Hex | Penggunaan |
|---|---|---|
| `AppColors.primary` | `#2563EB` | Aksi utama, ikon aktif, indikator navigasi, link |
| `AppColors.primaryDark` | `#1D4ED8` | Highlight gelap, gradien lembut khusus banner penting |
| `AppColors.primarySoft` | `#EFF6FF` | Latar soft badge, ikon container, indikator nav aktif |
| `AppColors.background` | `#F8FAFC` | Latar belakang utama seluruh `Scaffold` |
| `AppColors.surface` | `#FFFFFF` | Kartu, AppBar, NavigationBar, Dialog, BottomSheet, Input |
| `AppColors.textPrimary` | `#0F172A` | Judul halaman, judul section, nilai utama |
| `AppColors.textSecondary` | `#64748B` | Subjudul, caption, metadata, ikon sekunder |
| `AppColors.border` | `#E2E8F0` | Border halus 1px pada kartu, AppBar, NavigationBar, input |
| `AppColors.success` / Soft | `#16A34A` / `#F0FDF4` | Status hadir, aktif, disetujui, valid |
| `AppColors.warning` / Soft | `#D97706` / `#FFFBEB` | Status terlambat, menunggu, peringatan |
| `AppColors.danger` / Soft | `#DC2626` / `#FEF2F2` | Status ditolak, error, nonaktif, aksi hapus |
| `AppColors.info` / Soft | `#0284C7` / `#F0F9FF` | Status izin, informasi netral, filter aktif |

### B. Tipografi, Spasi, Radius & Bayangan
- **Tipografi (`AppTypography`)**: Hierarki terpusat — Page Title (`22px`, semibold/bold), Section Title (`16px`, semibold), Card Title (`15px`, semibold), Body (`14px`), Caption (`12px`), Button (`14.5px`, semibold).
- **Spacing (`AppSpacing`)**: Skala konsisten `4 / 8 / 12 / 16 / 20 / 24 / 32`.
- **Radius (`AppRadius`)**: `sm: 8`, `md: 12`, `lg: 16`, `xl: 20`, `pill: 999`.
- **Shadow (`AppShadows`)**: Bayangan ultra-halus (`AppShadows.card`, `AppShadows.soft`) dipadukan dengan border `1px` `#E2E8F0`.

### C. Global `AppTheme` (`lib/core/theme/app_theme.dart`)
- Material 3 `ThemeData` lengkap: `AppBarTheme` putih bersih dengan separator border bawah `1px`, `CardThemeData`, `InputDecorationTheme`, `FilledButtonThemeData`, `ElevatedButtonThemeData`, `OutlinedButtonThemeData`, `TextButtonThemeData`, `ChipThemeData`, `NavigationBarThemeData`, `DialogThemeData`, `BottomSheetThemeData`, `SnackBarThemeData`, dan `DividerThemeData`.
- Alias kompatibilitas mundur (`primaryNavy`, `secondaryNavy`, `accentGold`, `goldLight`, dll.) dipertahankan agar seluruh layar dan test yang mereferensikan konstanta `AppTheme` tetap berjalan stabil tanpa breaking change.

---

## 3. Daftar File Baru & File yang Diperbarui

### A. File Baru (2 File)
1. `lib/core/theme/app_tokens.dart` — Design tokens terpusat (`AppColors`, `AppSpacing`, `AppRadius`, `AppShadows`, `AppTypography`).
2. `lib/widgets/enterprise_components.dart` — Komponen reusable Modern Enterprise Clean UI:
   - `EnterpriseCard` (surface putih, border `#E2E8F0`, shadow halus, opsional `onTap`)
   - `EnterpriseSectionHeader` (judul section + subjudul + trailing opsional)
   - `EnterpriseStatCard` (kartu metrik informatif dengan soft icon badge)
   - `EnterpriseInfoBanner` (varian `.info`, `.success`, `.warning`, `.danger`)
   - `EnterprisePillBadge` (pill status konsisten dengan soft background)
   - `buildEnterpriseAppBar` (AppBar putih enterprise dengan border bawah 1px)

### B. File Global Theme & Reusable Widgets yang Diperbarui (7 File)
1. `lib/core/theme/app_theme.dart`
2. `lib/widgets/admin/admin_guard_scaffold.dart`
3. `lib/widgets/admin/admin_pagination_bar.dart`
4. `lib/widgets/admin/admin_crud_dialogs.dart`
5. `lib/widgets/placeholder_tab_view.dart`
6. `lib/widgets/profile_panel_view.dart`
7. `lib/widgets/state_feedback_views.dart`

### C. Halaman Auth, Splash, Shell & Shared yang Diperbarui (11 File)
1. `lib/main.dart` (Splash screen bersih dengan emblem enterprise)
2. `lib/screens/login_screen.dart` (Clean card login, validasi jelas, dialog konfigurasi Base URL server dipertahankan)
3. `lib/screens/auth/access_denied_screen.dart`
4. `lib/screens/auth/offline_session_screen.dart`
5. `lib/screens/auth/change_password_screen.dart`
6. `lib/screens/shells/admin_shell.dart` (AppBar enterprise, 5-tab NavigationBar dengan border atas, Beranda Admin dengan `EnterpriseStatCard` & kartu monitoring)
7. `lib/screens/shells/hr_shell.dart` (AppBar enterprise, 4-tab NavigationBar, Beranda HR dengan ringkasan cepat & akses langsung modul)
8. `lib/screens/shells/karyawan_shell.dart` (AppBar enterprise, 4-tab NavigationBar untuk Beranda, Riwayat, Pengajuan, Profil)
9. `lib/screens/attendance_summary_screen.dart` (Shared — Rekap Presensi Bulanan)
10. `lib/screens/classification_screen.dart` (Shared — Klasifikasi Gaussian Naïve Bayes)
11. `lib/screens/model_evaluation_screen.dart` (Shared — Evaluasi Model Prototipe)

### D. Halaman HR & Karyawan yang Diperbarui Langsung (11 File)
**HR:**
1. `lib/screens/hr/hr_attendance_monitoring_screen.dart`
2. `lib/screens/hr/hr_attendance_report_screen.dart`
3. `lib/screens/hr/hr_classification_report_screen.dart`
4. `lib/screens/hr/hr_leave_verification_screen.dart`
5. `lib/screens/hr/hr_overtime_approval_screen.dart`

**Karyawan:**
6. `lib/screens/dashboard_screen.dart` (Beranda presensi GPS/LBS, kartu jam digital + split Masuk/Pulang, tombol Presensi Masuk & Pulang, multi-lokasi geofence, kontrol kontekstual)
7. `lib/screens/karyawan/attendance_history_screen.dart`
8. `lib/screens/karyawan/leave_requests_screen.dart`
9. `lib/screens/karyawan/leave_request_form_screen.dart`
10. `lib/screens/karyawan/my_schedule_holidays_screen.dart`
11. `lib/screens/karyawan/overtime_history_screen.dart`

### E. Halaman Admin yang Terintegrasi Otomatis Melalui Design System (20 File)
Seluruh 20 layar daftar & form Admin di bawah `lib/screens/admin/` telah mengadopsi sistem desain baru secara menyeluruh melalui `AdminGuardScaffold`, `AppTheme`, `AdminPaginationBar`, dan `AdminCrudDialogs`:
- `admin_departments_screen.dart` & `department_form_screen.dart`
- `admin_positions_screen.dart` & `position_form_screen.dart`
- `admin_employees_screen.dart` & `employee_form_screen.dart`
- `admin_users_screen.dart` & `user_form_screen.dart`
- `admin_work_locations_screen.dart` & `work_location_form_screen.dart`
- `admin_work_schedules_screen.dart` & `work_schedule_form_screen.dart`
- `admin_employee_work_schedules_screen.dart` & `employee_work_schedule_form_screen.dart`
- `admin_holidays_screen.dart` & `holiday_form_screen.dart`
- `admin_employee_day_offs_screen.dart` & `employee_day_off_form_screen.dart`
- `admin_activity_logs_screen.dart` (read-only)

---

## 4. Fitur Bisnis & Kontrak Backend yang 100% Dipertahankan

Tidak ada satu pun perubahan pada backend Laravel (`presensi-prj-api`), database MySQL (`presensi_prj`), atau logika bisnis berikut:
- **Autentikasi & Sesi**: `POST /api/login`, `GET /api/user`, `GET /api/profile`, `PUT /api/profile/password`, `POST /api/logout`, penyimpanan token Sanctum (`TokenStorageService`), custom Base URL dinamis, `OfflineSessionScreen`, `AccessDeniedScreen`, dan auto-logout saat HTTP 401.
- **RBAC 3 Role**: Pemisahan eksplisit `admin`, `hr`, dan `karyawan` pada `AuthGate`, `AdminShell`, `HrShell`, `KaryawanShell`, dan `AdminGuardScaffold`.
- **Presensi GPS/LBS & Anti-Fake GPS**: Deteksi mock location, validasi akurasi & usia koordinat, handling `denied` / `deniedForever` + `openAppSettings`, pemilihan multi-lokasi kerja aktif, validasi radius geofence, check-in & check-out.
- **Pengajuan Izin/Sakit & Multipart Upload**: Validasi tanggal, validasi ekstensi (`PDF/JPG/PNG`) & ukuran file (`<= 2 MB`), upload multipart ke `POST /api/leave-requests`.
- **Modul HR**: Monitoring presensi harian, verifikasi izin/sakit (`approve`/`reject`), persetujuan lembur (`approve`/`reject`), laporan presensi & ekspor CSV/PDF, laporan klasifikasi & ekspor.
- **Gaussian Naïve Bayes (`prototype-1.0`)**: 5 fitur penelitian (Jumlah Kehadiran, Jumlah Izin, Jumlah Sakit, Hari Kerja Terverifikasi, Persentase Kehadiran), penanganan `null` tetap tampil `-` / belum tersedia (tidak diubah ke `0`), larangan klasifikasi periode yang belum berakhir, log-posterior & probabilitas posterior, serta evaluasi model.
- **Seluruh 10 Modul Admin**: Departemen, Jabatan, Karyawan, Pengguna & Role, Lokasi Kerja, Jadwal Kerja, Penempatan Jadwal Karyawan, Hari Libur, Override Libur Karyawan, dan Activity Logs (read-only).

---

## 5. Audit Konsistensi, Temuan & Perbaikan

1. **Audit Warna Legacy**:
   - Hasil pemindaian rekursif pada seluruh file `.dart` di `lib/`: **0 kemunculan** `0xFF0D1B2A`, `0xFF1B263B`, `0xFFD4AF37`, maupun `0xFFF4E8C1`.
2. **Temuan Kontras Biru-di-atas-Biru (Diperbaiki)**:
   - Karena alias kompatibilitas `AppTheme.primaryNavy` dan `AppTheme.accentGold` sama-sama mengarah ke `AppColors.primary` (`#2563EB`), beberapa kartu ringkasan berwarna biru sebelumnya memakai foreground `accentGold`. Seluruhnya telah diaudit dan diperbaiki menggunakan `AppColors.surface` / `AppColors.primarySoft` pada:
     - `hr_attendance_monitoring_screen.dart`
     - `hr_attendance_report_screen.dart`
     - `hr_classification_report_screen.dart`
     - `hr_overtime_approval_screen.dart`
     - `my_schedule_holidays_screen.dart`
     - `overtime_history_screen.dart`
     - `dashboard_screen.dart`
3. **Temuan Regresi Widget Test (Diperbaiki Tanpa Mengubah Test)**:
   - **Duplicate text `'Verifikasi'` di `HrShell`**: Label stat card baru di `_buildHomeTab` bertabrakan dengan label tab `NavigationBar` `'Verifikasi'` pada 4 widget test HR. Diperbaiki dengan mengganti label kartu menjadi `'Modul Verifikasi'` di `lib/screens/shells/hr_shell.dart`.
   - **Ikon server di `LoginScreen`**: Test `Verifikasi tampilan Halaman Login` memeriksa keberadaan ikon `Icons.settings_ethernet_rounded`. Diperbaiki pada `lib/screens/login_screen.dart` tanpa mengubah gaya visual clean footer.
   - **Analyzer warnings/info**: 2 konstanta unused `accentGold` dihapus (`attendance_summary_screen.dart`, `classification_screen.dart`) dan null-aware element `?trailing` diterapkan pada `enterprise_components.dart`.

---

## 6. Hasil Pengujian & Verifikasi (Tahap 7)

| Pemeriksaan | Perintah | Hasil Aktual |
|---|---|---|
| Format Kode | `dart format --output=none --set-exit-if-changed lib test` | **PASS** (`108 files, 0 changed`) |
| Static Analysis | `flutter analyze` | **PASS** (`No issues found!`) |
| Automated Tests | `flutter test` | **PASS** (`149/149 All tests passed!`) |

> **Catatan Kejujuran Pengujian**:
> Seluruh 149 unit & widget test otomatis berjalan menggunakan `MockClient` (bukan pengujian live terhadap server Laravel atau tangkapan layar perangkat Android fisik). Pengujian visual langsung pada perangkat Android fisik / emulator dengan backend Laravel aktif (termasuk verifikasi E2E Tahap 6F.2.1 dan seterusnya) disarankan dilakukan sebagai langkah berikutnya menggunakan `flutter run`.
