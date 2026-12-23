# TAHAP 6E.7 — IMPLEMENTASI CRUD HOLIDAYS & EMPLOYEE DAY-OFFS (ADMIN)

- **Proyek**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)
- **Cakupan**: Frontend Flutter only (Backend Laravel & MySQL READ-ONLY / tidak diubah)
- **Status**: Selesai & terverifikasi dengan `dart format`, `flutter analyze`, dan `flutter test` (`MockClient`)

---

## 1. Ringkasan Implementasi

Tahap 6E.7 mengimplementasikan dua modul kalender operasional Admin berbasis `ApiClient` terpusat dan komponen Shared Admin UI (`AdminGuardScaffold`, `AdminPaginationBar`, `AdminStatusBadge`, dialog konfirmasi hapus), sembari menjaga kompatibilitas penuh terhadap `ScheduleHolidayService`, `MyScheduleModel`, serta fitur jadwal & presensi Karyawan:

1. **Holidays (Hari Libur Nasional/Perusahaan)** — CRUD penuh, filter yang benar-benar didukung backend saja (`tahun`, `bulan`, `status_libur`, `page`, `per_page`), dropdown departemen terintegrasi `AdminOrganizationService` yang hanya aktif dan wajib saat `berlaku_untuk == 'departemen'`, detail bottom sheet, dan konfirmasi hapus.
2. **Employee Day-Offs (Hari Libur / Override Karyawan)** — CRUD penuh, filter `id_employee`, `tipe_override` (`OFF`/`KERJA`), `tanggal_mulai`, `tanggal_selesai`, pagination, dropdown karyawan terintegrasi `AdminEmployeeService`, tampilan **karyawan read-only/disabled pada mode EDIT** (`id_employee` tidak pernah dikirim pada `PUT`), tampilan informasi `creator` jika tersedia, dan penanganan error HTTP `422` (termasuk duplikasi kombinasi `(id_employee, tanggal)`) secara transparan mengikuti pesan aktual backend.

---

## 2. Daftar File Baru & Diubah

### File Baru
| File | Deskripsi |
| --- | --- |
| `lib/services/admin/admin_calendar_service.dart` | `AdminCalendarService` modular berbasis `ApiClient` untuk CRUD, filter, dan wrapped pagination `/api/holidays` & `/api/employee-day-offs`. |
| `lib/screens/admin/holiday_form_screen.dart` | `HolidayFormScreen`: form tambah/edit hari libur dengan `DatePicker`, `jenis_libur`, `berlaku_untuk`, dropdown `id_department` kondisional (`departemen`), `status_libur`, `keterangan`, dan inline error HTTP `422`. |
| `lib/screens/admin/admin_holidays_screen.dart` | `AdminHolidaysScreen`: daftar hari libur, filter `tahun`/`bulan`/`status_libur`, pagination di `bottomNavigationBar`, detail bottom sheet, dan konfirmasi hapus. |
| `lib/screens/admin/employee_day_off_form_screen.dart` | `EmployeeDayOffFormScreen`: form tambah/edit override karyawan, mode edit menampilkan karyawan dalam kondisi **read-only/disabled** (`id_employee` tidak dikirim), `DatePicker`, pilihan `OFF`/`KERJA`, `alasan` (maks 255), serta tampilan pesan error HTTP `422` aktual dari backend. |
| `lib/screens/admin/admin_employee_day_offs_screen.dart` | `AdminEmployeeDayOffsScreen`: daftar override karyawan (nama, kode karyawan, tanggal, badge `OFF`/`KERJA`, alasan, dan `creator`), filter karyawan/tipe/rentang tanggal, pagination, detail bottom sheet, dan konfirmasi hapus. |
| `test/tahap_6e7_test.dart` | 12 unit & widget tests komprehensif untuk Tahap 6E.7 (`MockClient`). |
| `TAHAP_6E7_IMPLEMENTASI_HOLIDAYS_DAY_OFFS.md` | Laporan implementasi Tahap 6E.7. |

### File Diubah
| File | Perubahan |
| --- | --- |
| `lib/core/config/api_config.dart` | Menambahkan helper `employeeDayOffDetailUrl(int id)`. (`holidayDetailUrl(int id)` sudah tersedia sebelumnya.) |
| `lib/models/holiday_model.dart` | Menambahkan `HolidayValidator`, getter `isActive`, dan normalisasi tanggal ISO `YYYY-MM-DD` secara backward-compatible. |
| `lib/models/work_schedule_model.dart` | Memperkaya `EmployeeDayOffModel` secara backward-compatible dengan `idEmployee`, `tipeOverride` (`OFF`/`KERJA`), `createdBy`, `employee`, `creatorUsername`, `creatorRole`, `isWorkOverride`, `employeeDisplayLabel`, `creatorDisplayLabel`, serta `EmployeeDayOffValidator`. |
| `lib/screens/admin/admin_screens.dart` | Mengekspor 4 layar baru Holidays & Employee Day-Offs. |
| `lib/screens/shells/admin_shell.dart` | Injeksi `AdminCalendarService?` dan aktivasi menu **Hari Libur** serta **Hari Libur / Override Karyawan** pada Tab **Master** Admin (menu Activity Logs pada Tab Monitoring tetap placeholder untuk Tahap 6E.8). |
| `lib/main.dart` | Menyuntikkan `AdminCalendarService` (terhubung ke `AuthController.apiClient`) ke `AdminShell` melalui `AuthGate`. |

---

## 3. Kontrak Endpoint & Payload Terverifikasi

### A. Holidays (`HolidayController.php`)
- `GET /api/holidays` — Query didukung backend: `tahun` (`2000–2100`), `bulan` (`1–12`), `status_libur` (`Aktif`/`Tidak Aktif`), `page`, `per_page` (wrapped paginator, default `per_page=31`). Tidak mengirim parameter yang tidak didukung backend (`jenis_libur`, `berlaku_untuk`, `id_department`).
- `GET /api/holidays/{id}` — Detail hari libur beserta relasi `department`.
- `POST /api/holidays` & `PUT /api/holidays/{id}` — Payload:
  ```json
  {
    "tanggal": "2026-09-01",
    "nama_libur": "Maintenance Pabrik",
    "jenis_libur": "Perusahaan",
    "berlaku_untuk": "departemen",
    "id_department": 3,
    "status_libur": "Aktif",
    "keterangan": "Libur khusus unit produksi"
  }
  ```
  - Jika `berlaku_untuk != 'departemen'`, dropdown departemen dinonaktifkan dan `id_department` otomatis diset `null`.
- `DELETE /api/holidays/{id}` — Hapus hari libur dengan dialog konfirmasi.

### B. Employee Day-Offs (`EmployeeDayOffController.php`)
- `GET /api/employee-day-offs` — Query: `id_employee`, `tipe_override` (`OFF`/`KERJA`), `tanggal_mulai`, `tanggal_selesai`, `page`, `per_page` (wrapped paginator, relasi `employee` & `creator`).
- `GET /api/employee-day-offs/{id}` — Detail override karyawan.
- `POST /api/employee-day-offs` — Payload CREATE:
  ```json
  {
    "id_employee": 10,
    "tanggal": "2026-08-20",
    "tipe_override": "OFF",
    "alasan": "Tukar jadwal shift"
  }
  ```
- `PUT /api/employee-day-offs/{id}` — Payload UPDATE (**`id_employee` TIDAK pernah dikirim**):
  ```json
  {
    "tanggal": "2026-08-21",
    "tipe_override": "KERJA",
    "alasan": "Masuk khusus akhir pekan"
  }
  ```
- `DELETE /api/employee-day-offs/{id}` — Hapus override karyawan dengan dialog konfirmasi.

---

## 4. Validasi, Integrasi Relasi, & RBAC

- **Validasi**:
  - `HolidayValidator`: `tanggal` wajib `YYYY-MM-DD`, `nama_libur` wajib maksimal 150 karakter, `jenis_libur` (`Nasional`/`Cuti Bersama`/`Perusahaan`), `berlaku_untuk` (`reguler`/`semua`/`departemen`), `id_department` wajib saat `berlaku_untuk == 'departemen'`, `status_libur` (`Aktif`/`Tidak Aktif`).
  - `EmployeeDayOffValidator`: `id_employee` wajib (mode create), `tanggal` wajib `YYYY-MM-DD`, `tipe_override` (`OFF`/`KERJA`), `alasan` maksimal 255 karakter.
  - Duplikasi `(id_employee, tanggal)` atau error validasi lain dari backend (HTTP `422`) ditampilkan langsung sesuai pesan aktual backend tanpa mengasumsikan seluruh `422` adalah duplikasi.
- **Integrasi `DepartmentModel` & `EmployeeModel`**:
  - `HolidayFormScreen` memuat departemen melalui `AdminOrganizationService.fetchDepartments(perPage: 100)` dan mengirim integer `id_department` (bukan nama departemen).
  - `AdminEmployeeDayOffsScreen` & `EmployeeDayOffFormScreen` memuat karyawan melalui `AdminEmployeeService.fetchEmployees(perPage: 100)` dan mengirim integer `id_employee` (bukan nama karyawan).
- **RBAC**:
  - Seluruh layar CRUD dibungkus `AdminGuardScaffold` sehingga role `hr` dan `karyawan` ditolak (`Akses Khusus Administrator`).
  - Hak akses read-only HR dan fitur jadwal pribadi Karyawan (`/api/my-schedule` & `GET /api/holidays` via `ScheduleHolidayService`) tetap utuh tanpa perubahan.

---

## 5. Hasil Verifikasi & Pengujian

Perintah yang dijalankan:
1. `dart format --output=none --set-exit-if-changed lib test` → **PASS** (`Formatted 102 files (0 changed)`).
2. `flutter analyze` → **PASS** (`No issues found!`).
3. `flutter test` → **PASS** (**140/140 tests passed**, terdiri dari 128 test lama tanpa regresi + 12 test baru di `test/tahap_6e7_test.dart`).

### Cakupan Test Baru (`test/tahap_6e7_test.dart`)
- Parsing `HolidayModel` (relasi `department`, ISO date, `berlakuUntukLabel`, `isActive`) & `HolidayValidator` (`id_department` wajib untuk scope `departemen`).
- Parsing `EmployeeDayOffModel` (`employee`, `creator`, `OFF`/`KERJA`, backward-compatible payload minimal `MyScheduleModel`) & `EmployeeDayOffValidator`.
- `AdminCalendarService`: wrapped paginator `fetchHolidays` (memastikan hanya filter `tahun`, `bulan`, `status_libur` yang dikirim), create/update (clear `id_department` saat non-departemen)/delete holiday, `fetchEmployeeDayOffs` (filter `id_employee`, `tipe_override`, `tanggal_mulai`, `tanggal_selesai`), duplikasi `422`, verifikasi `id_employee` **tidak dikirim** saat update day-off, serta penanganan HTTP `401`, `403`, `404`, `422`, `500`.
- Widget tests: `HolidayFormScreen` (validasi departemen wajib & kirim integer `id_department`), `AdminHolidaysScreen` (filter status, pagination, hapus), `EmployeeDayOffFormScreen` (mode edit karyawan read-only & tampilkan error `422` duplikat), `AdminEmployeeDayOffsScreen` (tampilan creator, filter `KERJA`, pagination, hapus), Admin-only guard menolak `hr` & `karyawan`, serta navigasi `AdminShell` ke kedua menu.

---

## 6. Kendala, Keterbatasan, & Penegasan Pengujian

- **Dropdown Options Limit**: Opsi dropdown departemen dan karyawan menggunakan `per_page=100` sesuai kontrak paginator backend; pada mode edit, item eksisting tetap dipertahankan melalui mekanisme fallback agar tidak hilang jika berada di luar halaman pertama.
- **Penegasan MockClient vs E2E**: Seluruh pengujian otomatis pada tahap ini dijalankan menggunakan `MockClient` (unit & widget test Flutter). Pengujian End-to-End (E2E) langsung terhadap server Laravel live, database MySQL `presensi_prj`, dan perangkat Android fisik belum dijalankan.
- **Batas Tahap**: Modul **Activity Logs** belum dikerjakan karena merupakan cakupan Tahap 6E.8.
