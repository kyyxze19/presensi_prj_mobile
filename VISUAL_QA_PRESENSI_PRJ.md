# LAPORAN VISUAL QUALITY ASSURANCE (VQA) — PRESENSI PRJ
## Modern Enterprise Clean UI Design System

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Tanggal Pengujian**: 23 Desember 2026  
**Metode Pengujian**: Eksekusi aktual `flutter run` + pengambilan screenshot aktual via `adb screencap` + inspeksi visual pixel-per-pixel pada 45 tangkapan layar Android.

### Lingkungan Pengujian Aktual
1. **Perangkat Android Fisik (Live App `lib/main.dart` + Live Laravel API)**
   - Perangkat: **Samsung `SM S731B`** (`RRCYA00RFCL`, Android 17 / API 37, resolusi `1080×2340`, `450 dpi`).
   - Cakupan live: `Beranda Admin` (sesi Admin aktif pada perangkat fisik terhubung ke server Laravel live).
2. **Android Emulator (Live App `lib/main.dart` & Render Produksi Semua Role)**
   - Perangkat: **Google `Pixel 9 Pro API 35`** (`emulator-5554`, resolusi `1280×2856`, `480 dpi`).
   - **Live `lib/main.dart`**: `LoginScreen` (default, validasi input kosong, keyboard Android aktif, dan dialog `Konfigurasi Server API`).
   - **Render Produksi Semua Role (VQA Preview Harness Sementara + `MockClient`)**: Seluruh halaman produksi Admin, HR, Karyawan, Shared, Form, dan state Empty/Error dirender langsung oleh Flutter Engine Android pada `Pixel 9 Pro API 35` menggunakan data `MockClient` (karena password live tidak disimpan di kode dan akun role `hr` belum tersedia pada database MySQL live). File harness sementara langsung dihapus setelah pengambilan screenshot.

> **Keterbatasan & Kejujuran Pengujian**:
> - Pengujian visual **bukan** menggantikan pengujian E2E live autentikasi 3 role terhadap server Laravel & MySQL.
> - Halaman yang **belum** sempat diambil screenshot-nya secara terpisah pada sesi ini (11 layar turunan Admin yang menggunakan pola identik dengan `AdminDepartmentsScreen`/`DepartmentFormScreen` yaitu: `AdminPositionsScreen`, `PositionFormScreen`, `UserFormScreen`, `WorkLocationFormScreen`, `WorkScheduleFormScreen`, `AdminEmployeeWorkSchedulesScreen`, `EmployeeWorkScheduleFormScreen`, `HolidayFormScreen`, `AdminEmployeeDayOffsScreen`, `EmployeeDayOffFormScreen`, serta dialog hapus & bottom sheet detail) **tidak diklaim lolos inspeksi visual individual** dan dicatat eksplisit pada Bagian 7.

---

## 1. Daftar Halaman yang Berhasil Diperiksa (45 Screenshot Aktual)

### A. Autentikasi & State Sistem (Live `lib/main.dart` + Emulator)
| No | Halaman / State | Sumber Eksekusi | File Screenshot | Status Visual |
|---|---|---|---|---|
| 1 | Login Screen (Default) | Live `main.dart` (`Pixel 9 Pro`) | `vqa_screenshots/02_emu_live_login.png` | **LOLOS STANDAR** |
| 2 | Login Screen (Validasi Kosong) | Live `main.dart` (`Pixel 9 Pro`) | `vqa_screenshots/03_emu_live_login_validation.png` | **LOLOS STANDAR** |
| 3 | Login Screen (Keyboard Android Aktif) | Live `main.dart` (`Pixel 9 Pro`) | `vqa_screenshots/04_emu_live_login_keyboard.png` | **LOLOS STANDAR** |
| 4 | Dialog Konfigurasi Server API | Live `main.dart` (`Pixel 9 Pro`) | `vqa_screenshots/05_emu_live_server_dialog.png` | **LOLOS (Catatan Low)** |
| 5 | Ubah Password (`ChangePasswordScreen`) | Emulator `Pixel 9 Pro` | `vqa_screenshots/43_change_password.png` | **LOLOS STANDAR** |
| 6 | Akses Ditolak (`AccessDeniedScreen`) | Emulator `Pixel 9 Pro` | `vqa_screenshots/44_access_denied.png` | **LOLOS STANDAR** |
| 7 | Sesi Offline (`OfflineSessionScreen`) | Emulator `Pixel 9 Pro` | `vqa_screenshots/45_offline_session.png` | **LOLOS STANDAR** |
| 8 | Empty State (`AppEmptyView`) | Emulator `Pixel 9 Pro` | `vqa_screenshots/46_state_empty.png` | **LOLOS (Catatan Low)** |
| 9 | Error State (`AppErrorView`) | Emulator `Pixel 9 Pro` | `vqa_screenshots/47_state_error.png` | **LOLOS STANDAR** |

### B. Role Admin (Fisik `SM S731B` + Emulator `Pixel 9 Pro`)
| No | Halaman | Sumber Eksekusi | File Screenshot | Status Visual |
|---|---|---|---|---|
| 10 | Beranda Admin (Fisik Live) | **Live `main.dart` (`SM S731B`)** | `vqa_screenshots/01_live_admin_beranda.png` | **PERLU POLESAN (Medium)** |
| 11 | Beranda Admin (Emulator) | Emulator `Pixel 9 Pro` | `vqa_screenshots/10_admin_beranda.png` | **PERLU POLESAN (Medium)** |
| 12 | Tab Master Data (`AdminShell`) | Emulator `Pixel 9 Pro` | `vqa_screenshots/10b_admin_tab_master.png` | **LOLOS STANDAR** |
| 13 | Tab Operasional (`AdminShell`) | Emulator `Pixel 9 Pro` | `vqa_screenshots/10c_admin_tab_operasional.png` | **LOLOS STANDAR** |
| 14 | Tab Monitoring (`AdminShell`) | Emulator `Pixel 9 Pro` | `vqa_screenshots/10d_admin_tab_monitoring.png` | **LOLOS STANDAR** |
| 15 | Tab Profil Admin (`AdminShell`) | Emulator `Pixel 9 Pro` | `vqa_screenshots/10e_admin_tab_profil.png` | **LOLOS (Catatan Low)** |
| 16 | Kelola Departemen | Emulator `Pixel 9 Pro` | `vqa_screenshots/11_admin_departments.png` | **PERLU POLESAN (Medium)** |
| 17 | Form Tambah Departemen | Emulator `Pixel 9 Pro` | `vqa_screenshots/12_admin_department_form.png` | **LOLOS STANDAR** |
| 18 | Kelola Data Karyawan | Emulator `Pixel 9 Pro` | `vqa_screenshots/13_admin_employees.png` | **PERLU PERBAIKAN (High)** |
| 19 | Form Tambah Karyawan | Emulator `Pixel 9 Pro` | `vqa_screenshots/14_admin_employee_form.png` | **LOLOS (Catatan Medium)** |
| 20 | Kelola Akun Pengguna | Emulator `Pixel 9 Pro` | `vqa_screenshots/15_admin_users.png` | **PERLU POLESAN (Medium)** |
| 21 | Kelola Lokasi Kerja | Emulator `Pixel 9 Pro` | `vqa_screenshots/16_admin_work_locations.png` | **PERLU POLESAN (Medium)** |
| 22 | Kelola Jadwal Kerja | Emulator `Pixel 9 Pro` | `vqa_screenshots/17_admin_work_schedules.png` | **PERLU POLESAN (Medium)** |
| 23 | Kelola Hari Libur | Emulator `Pixel 9 Pro` | `vqa_screenshots/18_admin_holidays.png` | **PERLU POLESAN (Medium)** |
| 24 | Activity Logs (Read-Only) | Emulator `Pixel 9 Pro` | `vqa_screenshots/19_admin_activity_logs.png` | **LOLOS (Catatan Medium)** |

### C. Role HR (Emulator `Pixel 9 Pro`)
| No | Halaman | File Screenshot | Status Visual |
|---|---|---|---|
| 25 | Beranda HR (`HrShell`) | `vqa_screenshots/20_hr_beranda.png` | **PERLU POLESAN (Medium)** |
| 26 | Tab Verifikasi (`HrShell`) | `vqa_screenshots/20b_hr_tab_verifikasi.png` | **LOLOS STANDAR** |
| 27 | Tab Naïve Bayes (`HrShell`) | `vqa_screenshots/20c_hr_tab_naive_bayes.png` | **LOLOS (Catatan Low)** |
| 28 | Tab Laporan (`HrShell`) | `vqa_screenshots/20d_hr_tab_laporan.png` | **LOLOS STANDAR** |
| 29 | Monitoring Presensi Harian HR | `vqa_screenshots/21_hr_monitoring.png` | **PERLU PERBAIKAN (High)** |
| 30 | Verifikasi Izin & Sakit HR | `vqa_screenshots/22_hr_leave_verification.png` | **LOLOS STANDAR** |
| 31 | Persetujuan Lembur HR | `vqa_screenshots/23_hr_overtime.png` | **LOLOS (Catatan Medium)** |
| 32 | Laporan Presensi Bulanan HR | `vqa_screenshots/24_hr_attendance_report.png` | **PERLU PERBAIKAN (High)** |
| 33 | Laporan Klasifikasi HR | `vqa_screenshots/25_hr_classification_report.png` | **PERLU PERBAIKAN (High)** |

### D. Role Karyawan & Shared Modules (Emulator `Pixel 9 Pro`)
| No | Halaman | File Screenshot | Status Visual |
|---|---|---|---|
| 34 | Beranda Karyawan (`KaryawanShell` / `DashboardScreen`) | `vqa_screenshots/30_karyawan_beranda.png` | **LOLOS (Catatan Medium)** |
| 35 | Tab Riwayat & Rekap (`KaryawanShell`) | `vqa_screenshots/30b_karyawan_tab_riwayat.png` | **LOLOS STANDAR** |
| 36 | Tab Pengajuan & Jadwal (`KaryawanShell`) | `vqa_screenshots/30c_karyawan_tab_pengajuan.png` | **LOLOS STANDAR** |
| 37 | Tab Profil Karyawan (`KaryawanShell`) | `vqa_screenshots/30d_karyawan_tab_profil.png` | **LOLOS STANDAR** |
| 38 | Riwayat Presensi Harian | `vqa_screenshots/31_karyawan_attendance_history.png` | **PERLU POLESAN (Medium)** |
| 39 | Jadwal Kerja & Hari Libur | `vqa_screenshots/32_karyawan_schedule_holidays.png` | **LOLOS (Catatan Medium)** |
| 40 | Lembur Pribadi | `vqa_screenshots/33_karyawan_overtime.png` | **LOLOS (Catatan Medium)** |
| 41 | Riwayat Pengajuan Izin & Sakit | `vqa_screenshots/34_karyawan_leave_requests.png` | **LOLOS STANDAR** |
| 42 | Form Ajukan Izin / Sakit | `vqa_screenshots/35_karyawan_leave_form.png` | **PERLU PERBAIKAN (High)** |
| 43 | Rekapitulasi Presensi (Shared) | `vqa_screenshots/40_shared_summary.png` | **LOLOS STANDAR** |
| 44 | Klasifikasi Naïve Bayes (Shared) | `vqa_screenshots/41_shared_classification.png` | **LOLOS STANDAR** |
| 45 | Evaluasi Model Prototipe (Shared) | `vqa_screenshots/42_shared_evaluation.png` | **LOLOS (Catatan Medium)** |

---

## 2. Bukti Screenshot Aktual per Role

Seluruh 45 tangkapan layar aktual disimpan di folder `vqa_screenshots/`:

- **Login & Auth (Live `Pixel 9 Pro`)**:
  - ![Login Default](vqa_screenshots/02_emu_live_login.png)
  - ![Login Keyboard Open](vqa_screenshots/04_emu_live_login_keyboard.png)
  - ![Server Config Dialog](vqa_screenshots/05_emu_live_server_dialog.png)
- **Admin (Live Fisik `SM S731B` & Emulator `Pixel 9 Pro`)**:
  - ![Beranda Admin Live SM S731B](vqa_screenshots/01_live_admin_beranda.png)
  - ![Admin Master Data](vqa_screenshots/10b_admin_tab_master.png)
  - ![Admin Data Karyawan](vqa_screenshots/13_admin_employees.png)
  - ![Admin Activity Logs](vqa_screenshots/19_admin_activity_logs.png)
- **HR (`Pixel 9 Pro`)**:
  - ![Beranda HR](vqa_screenshots/20_hr_beranda.png)
  - ![Monitoring Presensi HR](vqa_screenshots/21_hr_monitoring.png)
  - ![Verifikasi Izin & Sakit HR](vqa_screenshots/22_hr_leave_verification.png)
  - ![Laporan Presensi HR](vqa_screenshots/24_hr_attendance_report.png)
  - ![Laporan Klasifikasi HR](vqa_screenshots/25_hr_classification_report.png)
- **Karyawan & Shared (`Pixel 9 Pro`)**:
  - ![Beranda Karyawan](vqa_screenshots/30_karyawan_beranda.png)
  - ![Form Pengajuan Izin/Sakit](vqa_screenshots/35_karyawan_leave_form.png)
  - ![Rekap Presensi](vqa_screenshots/40_shared_summary.png)
  - ![Klasifikasi Naïve Bayes](vqa_screenshots/41_shared_classification.png)

---

## 3. Temuan Masalah Visual & Tingkat Prioritas

Tidak ditemukan **Critical** crash, render exception, atau layout overflow (`RenderFlex overflowed`) pada 45 layar yang diperiksa. Namun inspeksi visual pixel-per-pixel menemukan **4 masalah High**, **7 masalah Medium**, dan **4 catatan Low**:

### A. PRIORITAS HIGH (Wajib Diperbaiki — Kontras / Elemen Tidak Terlihat / Tertutup)

#### `[VQA-H1]` Ikon Tombol "Izin" Tidak Terlihat (Biru di atas Biru) pada Form Pengajuan Izin / Sakit
- **Halaman**: `LeaveRequestFormScreen` (`lib/screens/karyawan/leave_request_form_screen.dart:705-717`)
- **Bukti**: `vqa_screenshots/35_karyawan_leave_form.png`
- **Temuan**: Saat tombol pilihan jenis pengajuan `"Izin"` dalam keadaan aktif (`selected == true`), background container memakai `AppTheme.primaryNavy` (`#2563EB`) sedangkan warna ikonnya memakai `AppTheme.accentGold` yang pada design system baru juga bernilai `#2563EB`. Akibatnya ikon di sebelah kiri tulisan `"Izin"` benar-benar menyatu dengan background (tidak terlihat) dan membuat label `"Izin"` tampak miring ke kanan.
- **Rekomendasi**: Ubah warna ikon saat `selected == true` dari `AppTheme.accentGold` menjadi `AppColors.surface` (`#FFFFFF`).

#### `[VQA-H2]` Kontras Sangat Rendah pada Kartu Ringkasan Laporan Presensi & Laporan Klasifikasi HR
- **Halaman**:
  - `HrAttendanceReportScreen` (`lib/screens/hr/hr_attendance_report_screen.dart` sekitar baris 818–890)
  - `HrClassificationReportScreen` (`lib/screens/hr/hr_classification_report_screen.dart` sekitar baris 890–960)
- **Bukti**: `vqa_screenshots/24_hr_attendance_report.png` & `vqa_screenshots/25_hr_classification_report.png`
- **Temuan**: Kartu "Ringkasan Periode" dan "Distribusi Klasifikasi" menggunakan background biru solid (`#2563EB`), tetapi angka metrik di dalamnya dirender langsung memakai warna hijau (`#16A34A`), oranye (`#D97706`), cyan (`#0284C7`), dan merah (`#DC2626`). Kombinasi hijau/cyan/merah di atas biru royal (`#2563EB`) gagal standar keterbacaan WCAG dan sangat sulit dibaca.
- **Rekomendasi**: Ubah container ringkasan menjadi `EnterpriseCard` putih bersih (`#FFFFFF`) dengan tile metrik berlatar soft tint (`AppColors.successSoft`, `AppColors.warningSoft`, `AppColors.infoSoft`, `AppColors.dangerSoft`) sehingga angka berwarna kontras tinggi, seragam dengan estetika Modern Enterprise Clean UI.

#### `[VQA-H3]` Kontras Rendah Indikator Status & Catatan Kaki pada Banner Biru Monitoring Presensi HR
- **Halaman**: `HrAttendanceMonitoringScreen` (`lib/screens/hr/hr_attendance_monitoring_screen.dart`)
- **Bukti**: `vqa_screenshots/21_hr_monitoring.png`
- **Temuan**: Pada kartu biru "Ringkasan Presensi Tercatat", titik indikator warna biru muda (`Izin: 0`), hijau (`Hadir: 2`), dan teks catatan kaki italic di bagian bawah kartu memiliki kontras rendah terhadap latar biru royal `#2563EB`.
- **Rekomendasi**: Konversi kartu ringkasan menjadi `EnterpriseCard` putih bersih dengan `EnterprisePillBadge` (soft background + dark/semantic text) dan teks catatan kaki `AppColors.textSecondary` (`#64748B`).

#### `[VQA-H4]` FloatingActionButton Menutupi Aksi "Edit / Hapus" pada Item Terbawah Daftar Karyawan
- **Halaman**: `AdminEmployeesScreen` (`lib/screens/admin/admin_employees_screen.dart`) — dan pola serupa pada layar CRUD Admin lain saat item >= 3 dan pagination bar aktif.
- **Bukti**: `vqa_screenshots/13_admin_employees.png`
- **Temuan**: Saat daftar karyawan berada di posisi scroll awal (dan `AdminPaginationBar` terpasang di bawah), `FloatingActionButton.extended` (`+ Tambah Karyawan`) mengambang tepat di atas tombol `Edit` dan `Hapus` milik kartu baris terakhir yang terlihat (`Dedi Kurniawan`). Meski `ListView` memiliki bottom padding `88px` saat di-scroll penuh, pada posisi diam hal ini mengganggu aksesibilitas visual.
- **Rekomendasi**: Pindahkan tombol `+ Tambah` ke action AppBar atau bar filter atas, atau gunakan `FloatingActionButton` ringkas dengan jarak aman, agar tidak pernah menutupi baris aksi `Edit`/`Hapus` kartu data.

---

### B. PRIORITAS MEDIUM (Konsistensi Hirarki Visual & Estetika Enterprise)

#### `[VQA-M1]` Judul Entitas pada Kartu Daftar & Header Section Memakai Warna Biru Primer (`#2563EB`)
- **Halaman**: `AdminDepartmentsScreen`, `AdminEmployeesScreen`, `AdminUsersScreen`, `AdminWorkLocationsScreen`, `AdminWorkSchedulesScreen`, `AdminHolidaysScreen`, `AdminActivityLogsScreen`, `EmployeeFormScreen`, `AttendanceSummaryScreen`, `ClassificationScreen`, `ModelEvaluationScreen`, `HrAttendanceMonitoringScreen`, `HrLeaveVerificationScreen`, `HrOvertimeApprovalScreen`, `LeaveRequestFormScreen`, `ChangePasswordScreen`.
- **Bukti**: `11_admin_departments.png`, `13_admin_employees.png`, `15_admin_users.png`, `40_shared_summary.png`, `41_shared_classification.png`, dsb.
- **Temuan**: Karena komponen lama mereferensikan `AppTheme.primaryNavy` untuk teks judul kartu (yang pada tema lama berwarna Navy sangat gelap `#0D1B2A`), setelah token dipetakan ke `#2563EB`, seluruh nama karyawan/departemen/section kini tampil biru cerah dan secara visual bersaing dengan tombol aksi biru (`Edit`, `Lihat Detail`).
- **Rekomendasi**: Gunakan `AppColors.textPrimary` (`#0F172A`) untuk seluruh judul kartu entitas dan judul section, serta cadangkan `#2563EB` khusus untuk elemen interaktif (tombol, link, tab aktif, ikon aksen).

#### `[VQA-M2]` Tombol Akses Cepat pada Beranda Admin & Beranda HR Berukuran Tidak Rata (`Wrap`)
- **Halaman**: `AdminShell` (`lib/screens/shells/admin_shell.dart`) & `HrShell` (`lib/screens/shells/hr_shell.dart`).
- **Bukti**: `01_live_admin_beranda.png`, `10_admin_beranda.png`, `20_hr_beranda.png`.
- **Temuan**: Pada kartu "Akses Cepat Monitoring (Read-Only)" di Beranda Admin dan "Aksi Operasional Naïve Bayes & Rekap (Aktif)" di Beranda HR, tombol-tombol tersusun vertikal di dalam `Wrap` dengan lebar berbeda-beda mengikuti panjang teks, meninggalkan ruang kosong tidak seimbang di sisi kanan kartu.
- **Rekomendasi**: Jadikan tombol aksi cepat selebar penuh (`width: double.infinity`) dengan alignment konsisten, atau susun sebagai `Row` 2 kolom yang simetris.

#### `[VQA-M3]` Duplikasi Informasi Geofence pada Beranda Admin
- **Halaman**: `AdminShell` (`lib/screens/shells/admin_shell.dart`).
- **Bukti**: `01_live_admin_beranda.png` & `10_admin_beranda.png`.
- **Temuan**: Informasi `Radius Geofence: 100 m / Kampus - Lokasi Uji` muncul di kartu statistik kiri, lalu diulang kembali tepat di bawahnya pada kartu `Lokasi Geofence Kantor Aktif`.
- **Rekomendasi**: Gabungkan koordinat ke dalam satu kartu ringkasan lokasi atau ganti kartu statistik kiri dengan metrik lain yang tidak duplikatif (misal jumlah lokasi aktif yang sudah tersedia dari response `/work-locations`).

#### `[VQA-M4]` Arah Ikon Pagination "Berikutnya" Tidak Konsisten pada Riwayat Presensi Karyawan
- **Halaman**: `AttendanceHistoryScreen` (`lib/screens/karyawan/attendance_history_screen.dart`).
- **Bukti**: `vqa_screenshots/31_karyawan_attendance_history.png`.
- **Temuan**: Tombol `Berikutnya` menampilkan ikon panah di sisi **kiri** teks (`> Berikutnya`), tidak konsisten dengan `AdminPaginationBar` (`< Sebelumnya` dan `Berikutnya >`).
- **Rekomendasi**: Gunakan `iconAlignment: IconAlignment.end` atau samakan dengan komponen `AdminPaginationBar`.

#### `[VQA-M5]` Kartu Header Biru Solid Masih Tersisa di 4 Halaman Turunan
- **Halaman**: `HrOvertimeApprovalScreen` (`23_hr_overtime.png`), `MyScheduleHolidaysScreen` (`32_karyawan_schedule_holidays.png`), `OvertimeHistoryScreen` (`33_karyawan_overtime.png`), `ModelEvaluationScreen` (`42_shared_evaluation.png`).
- **Temuan**: Keempat halaman tersebut masih menggunakan blok hero biru pekat (`#2563EB`), sedikit kontras secara gaya dengan halaman utama (`AdminShell`, `HrShell`, `DashboardScreen`, `AttendanceSummaryScreen`) yang sudah mengadopsi permukaan putih bersih (`EnterpriseCard`). Keterbacaan teks putih pada ke-4 halaman ini baik, tetapi transisi visual antarmuka akan lebih harmonis bila diselaraskan ke permukaan putih + aksen soft blue.
- **Rekomendasi**: Pertimbangkan menyelaraskan kartu hero menjadi `EnterpriseCard` putih dengan soft badge/tinted metrics pada iterasi polesan berikutnya.

#### `[VQA-M6]` Banner Teknis Sanctum & Pembedaan Visual Tombol Presensi Masuk vs Pulang pada Beranda Karyawan
- **Halaman**: `DashboardScreen` (`lib/screens/dashboard_screen.dart`).
- **Bukti**: `vqa_screenshots/30_karyawan_beranda.png`.
- **Temuan**:
  1. Banner hijau paling atas bertuliskan `"Terautentikasi via Laravel Sanctum sebagai 'budi_santoso' (karyawan)"` terkesan terlalu teknis (developer-facing) bagi pengguna akhir karyawan dan memakan ruang atas layar.
  2. Kartu aksi `Presensi Pulang` (saat status `Menunggu Masuk` / belum tersedia) masih memiliki border biru terang yang menyerupai tombol aktif.
  3. Teks dropdown lokasi kerja `"Kantor Pusat PT Prima Rama Jaya (Radius ..."` terpotong oleh ellipsis di akhir.
- **Rekomendasi**: Sembunyikan/sederhanakan banner teknis Sanctum (cukup tampilkan status aktif pada kartu profil), buat state `Menunggu Masuk` lebih muted (border `#E2E8F0` & opacity teks lebih lembut), dan hilangkan suffix `(Radius ...)` di teks item dropdown karena radius sudah tampil jelas di pill `Radius 100m`.

#### `[VQA-M7]` Teks Subjudul Stat Card Beranda Admin Dekat Tepi Kanan pada Layar 384dp (`SM S731B`)
- **Halaman**: `AdminShell` (`lib/screens/shells/admin_shell.dart`).
- **Bukti**: `vqa_screenshots/01_live_admin_beranda.png`.
- **Temuan**: Pada kartu statistik kanan (`Modul Admin: 10 Aktif`), subjudul `"Master, Operasional, Audit"` nyaris menyentuh tepi kanan kartu pada layar `1080px / 450dpi` (`384dp`). Pada perangkat lebih kecil (`360dp`) atau `fontScale > 1.1`, teks ini rawan terpotong.
- **Rekomendasi**: Persingkat label menjadi `"Master & Audit"` atau pastikan `maxLines: 2` / `overflow: TextOverflow.ellipsis` diterapkan aman.

---

### C. PRIORITAS LOW (Polesan Minor & UX Copy)

1. **`[VQA-L1]` Label "Profil Karyawan" pada Profil Admin Non-Karyawan** (`10e_admin_tab_profil.png`): Ketika `id_employee == null`, bagian tengah masih berjudul `"Profil Karyawan"` padahal di kartu bawah tertulis `"ID Karyawan: Tidak tertaut"`. Sebaiknya ganti judul menjadi `"Identitas Pengguna"` atau sembunyikan kartu karyawan untuk Admin/HR tanpa relasi karyawan.
2. **`[VQA-L2]` Istilah Teknis Endpoint di Tab Naïve Bayes HR** (`20c_hr_tab_naive_bayes.png`): Deskripsi menu menampilkan string teknis `"jalankan POST /attendance-summaries/recalculate"` dan `"Jalankan POST /classifications/classify"`. Sebaiknya ubah ke bahasa pengguna bisnis (mis. `"Hitung ulang rekap presensi bulanan seluruh karyawan"`).
3. **`[VQA-L3]` Ikon `+` Hardcoded pada Tombol Aksi `AppEmptyView`** (`46_state_empty.png`): Tombol `"Muat Ulang"` menampilkan ikon `+` (`+ Muat Ulang`). Tambahkan parameter opsional `actionIcon` (default `Icons.refresh_rounded`).
4. **`[VQA-L4]` Scroll Safety pada Dialog Konfigurasi Server API** (`05_emu_live_server_dialog.png`): Pada layar vertikal kecil saat keyboard dibuka di dalam dialog, `content` sebaiknya dibungkus `SingleChildScrollView` agar tidak berisiko overflow.

---

## 4. Ringkasan Evaluasi Aspek Kualitas Visual

| Aspek Pemeriksaan | Status | Catatan Aktual |
|---|---|---|
| Konsistensi warna & typography | **Baik (dengan catatan High & Medium)** | Skema Modern Enterprise Clean konsisten; perlu perbaikan kontras di 3 halaman HR (`VQA-H2`, `VQA-H3`), 1 ikon form Karyawan (`VQA-H1`), dan warna judul entitas (`VQA-M1`). |
| Margin, padding, & spacing | **Sangat Baik** | Spasi antarkartu (12–16px) dan padding internal lega dan seragam di hampir seluruh layar. |
| Proporsi card & komponen | **Baik** | Kartu, pill badge, input, dan pagination bar proporsional; tombol akses cepat Beranda Admin/HR perlu disamakan lebarnya (`VQA-M2`). |
| Alignment ikon & teks | **Baik (1 bug High, 1 Medium)** | Mayoritas sejajar rapi; ditemukan 1 ikon tidak terlihat di tombol `Izin` (`VQA-H1`) dan posisi panah `> Berikutnya` terbalik (`VQA-M4`). |
| Keterbacaan informasi | **Baik (kecuali 3 kartu biru HR)** | Sangat mudah dibaca pada permukaan putih; perlu perbaikan pada kartu metrik berwarna di atas biru solid (`VQA-H2`, `VQA-H3`). |
| Konsistensi AppBar & Navigasi | **Sangat Baik** | Seluruh AppBar putih bersih berborder bawah `1px` dan `NavigationBar` 3 role (5 tab Admin, 4 tab HR, 4 tab Karyawan) rapi dan nyaman. |
| Form & Dialog | **Sangat Baik** | Input bersih, border fokus & error jelas (`03_emu_live_login_validation.png`, `12_admin_department_form.png`, `14_admin_employee_form.png`, `43_change_password.png`). |
| Daftar Data & Pagination | **Baik (1 catatan High)** | Kartu list rapi dan `AdminPaginationBar` jelas; FAB menutupi aksi item terbawah sebelum di-scroll (`VQA-H4`). |
| Empty, Loading, & Error State | **Sangat Baik** | `AppEmptyView` (`46_state_empty.png`), `AppErrorView` (`47_state_error.png`), `AccessDeniedScreen`, dan `OfflineSessionScreen` sangat bersih dan informatif. |
| Keyboard tidak menutupi input | **Lolos (Diuji Live)** | Terbukti pada `04_emu_live_login_keyboard.png`: form login menggulir naik mulus sehingga kolom Password & tombol `Masuk ke Sistem` tetap terlihat utuh. |
| Overflow / Clipping | **0 RenderFlex Overflow** | Tidak ada banner kuning-hitam overflow di seluruh 45 layar. Hanya ellipsis minor pada dropdown lokasi di `30_karyawan_beranda.png`. |

---

## 5. Daftar Halaman yang Sudah Memenuhi Standar Visual

Halaman-halaman berikut **telah diperiksa langsung melalui screenshot Android aktual** dan **sudah memenuhi standar Modern Enterprise Clean UI** (dengan maksimal catatan minor/Low):

1. `LoginScreen` (Default, Validasi, Keyboard Aktif, Server Config Dialog) — *Live `Pixel 9 Pro`*
2. `ChangePasswordScreen`
3. `AccessDeniedScreen`
4. `OfflineSessionScreen`
5. `AppEmptyView` & `AppErrorView`
6. `AdminShell` — Tab Master Data, Tab Operasional, Tab Monitoring, Tab Profil
7. `DepartmentFormScreen`
8. `AdminActivityLogsScreen`
9. `HrShell` — Tab Verifikasi, Tab Naïve Bayes, Tab Laporan
10. `HrLeaveVerificationScreen`
11. `HrOvertimeApprovalScreen`
12. `KaryawanShell` — Tab Riwayat & Rekap, Tab Pengajuan & Jadwal, Tab Profil
13. `DashboardScreen` (Beranda Karyawan)
14. `MyScheduleHolidaysScreen`
15. `OvertimeHistoryScreen`
16. `LeaveRequestsScreen`
17. `AttendanceSummaryScreen` (Shared)
18. `ClassificationScreen` (Shared)
19. `ModelEvaluationScreen` (Shared)

---

## 6. Daftar Halaman yang Masih Perlu Diperbaiki (Prioritas Eksekusi)

### Prioritas Tinggi (Harus Diperbaiki Sebelum Release)
1. **`LeaveRequestFormScreen`** — Perbaiki ikon tombol `"Izin"` yang tidak terlihat saat aktif (`VQA-H1`).
2. **`HrAttendanceReportScreen`** — Perbaiki kontras metrik warna di atas kartu biru (`VQA-H2`).
3. **`HrClassificationReportScreen`** — Perbaiki kontras metrik warna di atas kartu biru (`VQA-H2`).
4. **`HrAttendanceMonitoringScreen`** — Perbaiki kontras dot status & catatan kaki di atas kartu biru (`VQA-H3`).
5. **`AdminEmployeesScreen`** (dan cek layar CRUD Admin dengan pagination + FAB) — Cegah FAB menutupi tombol `Edit / Hapus` baris terakhir (`VQA-H4`).

### Prioritas Menengah (Sangat Disarankan untuk Polesan Akhir)
6. **`AdminShell` (Beranda) & `HrShell` (Beranda)** — Buat tombol akses cepat simetris/full-width (`VQA-M2`), hilangkan duplikasi info geofence di Admin (`VQA-M3`), rapikan subjudul stat card Admin (`VQA-M7`).
7. **Layar CRUD Admin (`Departments`, `Employees`, `Users`, `WorkLocations`, `WorkSchedules`, `Holidays`)** — Ubah warna judul entitas dari `#2563EB` menjadi `#0F172A` (`VQA-M1`).
8. **`AttendanceHistoryScreen`** — Perbaiki posisi ikon tombol `Berikutnya >` (`VQA-M4`).
9. **`DashboardScreen`** — Rapikan banner teknis Sanctum, state visual `Presensi Pulang` nonaktif, dan label dropdown lokasi (`VQA-M6`).

---

## 7. Halaman yang Belum Diinspeksi Individual (Di Luar 45 Screenshot)

Demi kejujuran QA, 11 layar turunan CRUD Admin berikut belum diambil screenshot individualnya (meskipun mewarisi komponen `AdminGuardScaffold`, `AppTheme`, dan `AdminPaginationBar` yang sama), sehingga **belum diklaim lolos VQA individual**:
- `AdminPositionsScreen` & `PositionFormScreen`
- `UserFormScreen`
- `WorkLocationFormScreen`
- `WorkScheduleFormScreen`
- `AdminEmployeeWorkSchedulesScreen` & `EmployeeWorkScheduleFormScreen`
- `HolidayFormScreen`
- `AdminEmployeeDayOffsScreen` & `EmployeeDayOffFormScreen`
- Dialog konfirmasi hapus (`AdminCrudDialogs`) & bottom sheet detail per modul

---

## 8. Rekomendasi Langkah Berikutnya

1. Terapkan perbaikan **4 temuan High (`VQA-H1` s.d. `VQA-H4`)** dan **temuan Medium utama (`VQA-M1`, `VQA-M2`, `VQA-M4`, `VQA-M6`)** pada fase Visual Polish singkat tanpa menyentuh logika bisnis/backend.
2. Ambil ulang screenshot khusus untuk halaman yang diperbaiki + verifikasi visual 11 layar form/turunan Admin yang belum tercapture.
3. Lanjutkan pengujian E2E live autentikasi 3 role (Tahap 6F.2.1+) pada perangkat fisik setelah perbaikan visual dinyatakan lulus.
