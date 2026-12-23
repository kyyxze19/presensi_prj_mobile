# TAHAP 6E.6 — IMPLEMENTASI CRUD WORK SCHEDULES & EMPLOYEE WORK SCHEDULES (ADMIN)

- **Proyek**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)
- **Cakupan**: Frontend Flutter only (Backend Laravel & MySQL tetap READ-ONLY / tidak diubah)
- **Status**: Selesai & terverifikasi dengan `dart format`, `flutter analyze`, dan `flutter test` (`MockClient`)

---

## 1. Ringkasan Implementasi

Tahap 6E.6 mengimplementasikan dua modul operasional Admin secara modular menggunakan `ApiClient` terpusat, komponen Shared Admin UI (`AdminGuardScaffold`, `AdminPaginationBar`, `AdminStatusBadge`, dialog konfirmasi/blocked delete), serta model & service existing tanpa mengubah endpoint `/api/my-schedule` milik Karyawan maupun modul HR/Admin sebelumnya:

1. **Work Schedules (Jadwal Kerja)** — CRUD lengkap, filter tipe (`reguler`/`shift`) dan status (`Aktif`/`Tidak Aktif`), pagination wrapped paginator, konversi `TimeOfDay` → `HH:mm:00`, multi-select `hari_kerja`, detail bottom sheet, serta penanganan hapus ditolak HTTP `422` (jadwal masih ditugaskan kepada karyawan) dengan opsi cepat **Nonaktifkan Jadwal Kerja**.
2. **Employee Work Schedules (Penempatan Jadwal Karyawan)** — CRUD lengkap, integrasi dropdown `EmployeeModel` (`AdminEmployeeService`) dan `WorkScheduleModel` (`AdminScheduleService`), filter `id_employee` dan `id_schedule`, pagination, detail bottom sheet, proteksi **read-only `id_employee` pada mode EDIT** (tidak dikirim dalam payload `PUT`), serta penanganan error validasi **anti-overlap HTTP `422`** langsung dari backend.

---

## 2. Daftar File Baru & Diubah

### File Baru
| File | Deskripsi |
| --- | --- |
| `lib/models/employee_work_schedule_model.dart` | `EmployeeWorkScheduleModel` (beserta parsing relasi `employee` & `work_schedule`) dan `EmployeeWorkScheduleValidator` (validasi ID karyawan, ID jadwal, `berlaku_mulai`, serta `berlaku_sampai >= berlaku_mulai`). |
| `lib/services/admin/admin_schedule_service.dart` | `AdminScheduleService` berbasis `ApiClient` untuk CRUD & wrapped pagination `/api/work-schedules` dan `/api/employee-work-schedules`, plus helper `isScheduleDeleteConstraint`. |
| `lib/screens/admin/work_schedule_form_screen.dart` | `WorkScheduleFormScreen`: form tambah/edit jadwal kerja dengan `showTimePicker` (`HH:mm:00`), dukungan shift lintas malam, input toleransi `0–180` menit, `FilterChip` multi-select `hari_kerja` (`Senin–Minggu`), dan inline HTTP `422`. |
| `lib/screens/admin/admin_work_schedules_screen.dart` | `AdminWorkSchedulesScreen`: daftar jadwal kerja, filter `tipe_jadwal` & `status_jadwal`, pagination di `bottomNavigationBar`, detail bottom sheet, dan alur delete `422` → nonaktifkan. |
| `lib/screens/admin/employee_work_schedule_form_screen.dart` | `EmployeeWorkScheduleFormScreen`: form tambah/edit penempatan jadwal karyawan, mode edit menampilkan karyawan dalam kondisi **read-only/disabled** (`id_employee` tidak dikirim), `DatePicker` untuk `berlaku_mulai`/`berlaku_sampai`, dan tampilan pesan error anti-overlap HTTP `422`. |
| `lib/screens/admin/admin_employee_work_schedules_screen.dart` | `AdminEmployeeWorkSchedulesScreen`: daftar penempatan jadwal karyawan, filter dropdown karyawan & jadwal, reset filter, pagination, detail bottom sheet, dan konfirmasi hapus. |
| `test/tahap_6e6_test.dart` | 13 unit & widget tests komprehensif untuk Tahap 6E.6 (`MockClient`). |
| `TAHAP_6E6_IMPLEMENTASI_WORK_SCHEDULES.md` | Laporan implementasi Tahap 6E.6. |

### File Diubah
| File | Perubahan |
| --- | --- |
| `lib/core/config/api_config.dart` | Menambahkan helper `workScheduleDetailUrl(int id)` dan `employeeWorkScheduleDetailUrl(int id)`. |
| `lib/models/work_schedule_model.dart` | Menambahkan `WorkScheduleValidator` (`formatTimeOfDayToHms`, `parseHmsToTimeOfDay`, validasi nama/tipe/jam `HH:mm:ss`/toleransi `0–180`/hari kerja/status) dan getter `isActive` secara backward-compatible tanpa mengubah `MyScheduleModel`, `EmployeeDayOffModel`, maupun `TodayScheduleStatus`. |
| `lib/screens/admin/admin_screens.dart` | Mengekspor 4 layar baru Work Schedules & Employee Work Schedules. |
| `lib/screens/shells/admin_shell.dart` | Injeksi `AdminScheduleService?` dan aktivasi menu **Jadwal Kerja** serta **Penempatan Jadwal Karyawan** pada tab **Master** (dengan tetap menjaga menu Hari Libur & Jadwal OFF Khusus sebagai placeholder Tahap 6E berikutnya). |
| `lib/main.dart` | Menyuntikkan `AdminScheduleService` (terhubung ke `AuthController.apiClient`) ke `AdminShell` melalui `AuthGate`. |

---

## 3. Kontrak Endpoint & Payload yang Digunakan

### A. Work Schedules (`WorkScheduleController.php`)
- `GET /api/work-schedules` — Query: `tipe_jadwal` (`reguler`|`shift`), `status_jadwal` (`Aktif`|`Tidak Aktif`), `page`, `per_page` (wrapped paginator).
- `GET /api/work-schedules/{id}` — Detail jadwal kerja.
- `POST /api/work-schedules` & `PUT /api/work-schedules/{id}` — Payload:
  ```json
  {
    "nama_jadwal": "Shift Malam",
    "tipe_jadwal": "shift",
    "jam_masuk": "22:00:00",
    "jam_pulang": "06:00:00",
    "toleransi_menit": 15,
    "hari_kerja": ["Senin", "Selasa", "Rabu", "Kamis", "Jumat"],
    "status_jadwal": "Aktif"
  }
  ```
  - Tidak ada asumsi `jam_pulang > jam_masuk` sehingga shift lintas malam tetap valid.
  - `TimeOfDay` dikonversi menjadi `HH:mm:00` melalui `WorkScheduleValidator.formatTimeOfDayToHms`.
- `DELETE /api/work-schedules/{id}` — Jika server mengembalikan HTTP `422` karena jadwal masih ditugaskan kepada karyawan, dialog menampilkan pesan aktual backend dan menawarkan aksi cepat `PUT status_jadwal: "Tidak Aktif"`.

### B. Employee Work Schedules (`EmployeeWorkScheduleController.php`)
- `GET /api/employee-work-schedules` — Query: `id_employee`, `id_schedule`, `page`, `per_page` (wrapped paginator, relasi `employee` & `work_schedule`).
- `GET /api/employee-work-schedules/{id}` — Detail penempatan jadwal.
- `POST /api/employee-work-schedules` — Payload CREATE:
  ```json
  {
    "id_employee": 10,
    "id_schedule": 1,
    "berlaku_mulai": "2026-01-01",
    "berlaku_sampai": "2026-12-31"
  }
  ```
- `PUT /api/employee-work-schedules/{id}` — Payload UPDATE (**`id_employee` TIDAK pernah dikirim**):
  ```json
  {
    "id_schedule": 2,
    "berlaku_mulai": "2026-02-01",
    "berlaku_sampai": null
  }
  ```
- `DELETE /api/employee-work-schedules/{id}` — Hapus penempatan jadwal dengan dialog konfirmasi.

---

## 4. Penanganan Anti-Overlap, Integrasi Relasi, & RBAC

- **Anti-Overlap HTTP `422`**: Saat backend menolak create/update penempatan jadwal karena tumpang tindih rentang tanggal per karyawan, `EmployeeWorkScheduleFormScreen` menampilkan pesan error aktual dari backend pada banner error dan field error inline (`berlaku_mulai` / `berlaku_sampai`).
- **Integrasi `EmployeeModel` & `WorkScheduleModel`**: Dropdown memuat daftar karyawan melalui `AdminEmployeeService.fetchEmployees(perPage: 100)` (`emp.displayLabel`, menyimpan integer `id_employee`) dan daftar jadwal kerja melalui `AdminScheduleService.fetchWorkSchedules(perPage: 100)` (menyimpan integer `id_schedule`), dengan fallback item apabila ID eksisting berada di luar halaman pertama.
- **RBAC**:
  - Keempat layar CRUD dibungkus `AdminGuardScaffold` sehingga role `hr` dan `karyawan` ditolak secara eksplisit (`Akses Khusus Administrator`).
  - Endpoint dan halaman `/api/my-schedule` milik Karyawan serta mekanisme presensi GPS tidak diubah.

---

## 5. Hasil Verifikasi & Pengujian

Perintah yang dijalankan:
1. `dart format --output=none --set-exit-if-changed lib test` → **PASS** (`Formatted 96 files (0 changed)`).
2. `flutter analyze` → **PASS** (`No issues found!`).
3. `flutter test` → **PASS** (**128/128 tests passed**, terdiri dari 115 test lama tanpa regresi + 13 test baru di `test/tahap_6e6_test.dart`).

### Cakupan Test Baru (`test/tahap_6e6_test.dart`)
- Parsing `WorkScheduleModel` (termasuk `isActive` & `weeklyOffDays`) dan `EmployeeWorkScheduleModel` (`employee`, `work_schedule`, `formattedRange`).
- `WorkScheduleValidator` (`TimeOfDay` → `HH:mm:ss`, batas toleransi `0–180`, validasi `hari_kerja` minimal 1, max 100 karakter) & `EmployeeWorkScheduleValidator` (`berlaku_sampai >= berlaku_mulai`).
- `AdminScheduleService`: wrapped paginator + filter (`tipe_jadwal`, `status_jadwal`, `id_employee`, `id_schedule`), CRUD kedua modul, verifikasi `id_employee` **tidak dikirim** saat update assignment, deteksi constraint hapus `422`, serta penanganan HTTP `401`, `403`, `404`, `422` (anti-overlap), `500`.
- Widget tests: `WorkScheduleFormScreen` (validasi & shift lintas malam), `AdminWorkSchedulesScreen` (filter, pagination, delete `422` → nonaktifkan), `EmployeeWorkScheduleFormScreen` (mode edit `id_employee` read-only & banner anti-overlap `422`), `AdminEmployeeWorkSchedulesScreen` (pagination, detail sheet, hapus), guard RBAC (menolak `hr` & `karyawan`), serta navigasi `AdminShell` ke kedua menu.

---

## 6. Keterbatasan & Catatan Pengujian E2E

- **Dropdown Options Limit**: Pengambilan opsi dropdown karyawan & jadwal menggunakan `per_page=100` mengikuti kontrak paginator backend yang tidak memiliki endpoint dropdown khusus non-paginated; item eksisting pada mode edit tetap dipertahankan melalui fallback item.
- **Catatan E2E**: Seluruh pengujian otomatis pada tahap ini dijalankan menggunakan `MockClient` (unit & widget test Flutter). Pengujian End-to-End (E2E) langsung terhadap server Laravel live, database MySQL `presensi_prj`, dan perangkat Android fisik belum dijalankan pada tahap ini.
- **Batas Tahap**: Modul **Holidays**, **Employee Day-Offs**, dan **Activity Logs** belum diimplementasikan karena masuk cakupan tahap berikutnya (Tahap 6E.7–6E.8).
