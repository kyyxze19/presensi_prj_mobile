# LAPORAN IMPLEMENTASI TAHAP 6E.2 — SHARED ADMIN UI FOUNDATION + CRUD DEPARTMENTS & POSITIONS

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Scope**: Frontend Flutter Only — Fondasi Komponen Shared Admin UI + CRUD Departemen + CRUD Jabatan + Integrasi `AdminShell`  
**Backend & Database**: **READ-ONLY** (tidak ada perubahan pada controller, route, model, migration, seeder Laravel, maupun database MySQL).

---

## 1. File yang Dibuat & Diubah

### File Baru
- `lib/widgets/admin/admin_crud_dialogs.dart` — Komponen reusable `AdminStatusBadge`, `showAdminDeleteConfirmDialog`, `showAdminDeleteBlockedDialog` (penanganan HTTP `422` + opsi cepat Nonaktifkan), `showAdminSuccessSnackBar`, dan `showAdminErrorSnackBar`.
- `lib/widgets/admin/admin_pagination_bar.dart` — Komponen pagination reusable `AdminPaginationBar` (`Hal. X / Y`, `Total N data`, tombol `Sebelumnya`/`Berikutnya` dengan disabled state otomatis).
- `lib/widgets/admin/admin_guard_scaffold.dart` — Pembungkus `AdminGuardScaffold` dengan penjagaan RBAC ketat (`user.isAdmin`).
- `lib/models/position_model.dart` — `PositionModel` dan `PositionValidator`.
- `lib/services/admin/admin_organization_service.dart` — `AdminOrganizationService` (`AdminListResult<T>`, `AdminActionResult<T>`, CRUD Departemen & Jabatan melalui `ApiClient` terpusat).
- `lib/screens/admin/admin_departments_screen.dart` — Halaman daftar, filter status, pagination, detail bottom sheet, dan hapus/nonaktif Departemen.
- `lib/screens/admin/department_form_screen.dart` — Form tambah & edit Departemen dengan validasi klien & error inline HTTP `422`.
- `lib/screens/admin/admin_positions_screen.dart` — Halaman daftar, filter status, pagination, detail bottom sheet, dan hapus/nonaktif Jabatan.
- `lib/screens/admin/position_form_screen.dart` — Form tambah & edit Jabatan dengan validasi klien & error inline HTTP `422`.
- `test/tahap_6e2_test.dart` — Unit & widget test komprehensif Tahap 6E.2.
- `TAHAP_6E2_IMPLEMENTASI_DEPARTMENTS_POSITIONS.md` — Laporan implementasi Tahap 6E.2 ini.

### File Diubah
- `lib/core/config/api_config.dart` — Menambahkan helper URL detail `departmentDetailUrl(int id)` (`/api/departments/{id}`) dan `positionDetailUrl(int id)` (`/api/positions/{id}`) tanpa mengubah base URL default.
- `lib/models/department_model.dart` — Menambahkan `DepartmentValidator` dan getter `isActive` secara backward-compatible.
- `lib/screens/admin/admin_screens.dart` — Mengekspor seluruh layar baru Departemen & Jabatan.
- `lib/screens/shells/admin_shell.dart` — Injeksi opsional `AdminOrganizationService`, menghubungkan item **Departemen** & **Jabatan** secara aktif pada tab **Master** (menggantikan placeholder lama `"Departemen & Jabatan"`).
- `lib/main.dart` — Injeksi `sharedAdminOrgService` dari `AuthGate` ke `AdminShell`.

---

## 2. Endpoint yang Digunakan (Sesuai Audit Tahap 6E.1)

| Modul | Method & Endpoint | Parameter / Payload |
| :--- | :--- | :--- |
| **Departments** | `GET /api/departments` | Query: `status_departemen?` (`Aktif`\|`Tidak Aktif`), `page`, `per_page` |
| **Departments** | `GET /api/departments/{id}` | Detail departemen + `employees_count` |
| **Departments** | `POST /api/departments` | `{ kode_departemen (req, max:30), nama_departemen (req, max:100), deskripsi?, status_departemen }` |
| **Departments** | `PUT /api/departments/{id}` | `{ kode_departemen?, nama_departemen?, deskripsi?, status_departemen? }` |
| **Departments** | `DELETE /api/departments/{id}` | Hapus departemen; HTTP `422` jika masih digunakan karyawan -> dialog tawarkan Nonaktifkan (`PUT status_departemen: "Tidak Aktif"`) |
| **Positions** | `GET /api/positions` | Query: `status_jabatan?` (`Aktif`\|`Tidak Aktif`), `page`, `per_page` |
| **Positions** | `GET /api/positions/{id}` | Detail jabatan + `employees_count` |
| **Positions** | `POST /api/positions` | `{ kode_jabatan (req, max:30), nama_jabatan (req, max:100), level_jabatan? (max:50), deskripsi?, status_jabatan }` |
| **Positions** | `PUT /api/positions/{id}` | `{ kode_jabatan?, nama_jabatan?, level_jabatan?, deskripsi?, status_jabatan? }` |
| **Positions** | `DELETE /api/positions/{id}` | Hapus jabatan; HTTP `422` jika masih digunakan karyawan -> dialog tawarkan Nonaktifkan (`PUT status_jabatan: "Tidak Aktif"`) |

---

## 3. Implementasi CRUD

- **Daftar, Filter, & Pagination**: Kedua layar (`AdminDepartmentsScreen` dan `AdminPositionsScreen`) menampilkan kartu data lengkap (kode, nama, level jabatan khusus Positions, deskripsi ringkas, `employees_count`, `AdminStatusBadge`), filter status (`Semua`, `Aktif`, `Tidak Aktif`) yang otomatis reset ke halaman 1, `RefreshIndicator`, `AppLoadingView`, `AppEmptyView`, `AppErrorView`, dan `AdminPaginationBar` pada `bottomNavigationBar` agar tidak tertutup oleh `FloatingActionButton`.
- **Detail Bottom Sheet**: Memanggil `GET /api/departments/{id}` atau `GET /api/positions/{id}` untuk mengambil data terbaru, menampilkan seluruh atribut + tombol cepat `Edit` dan `Hapus`.
- **Form Create & Edit**: `DepartmentFormScreen` dan `PositionFormScreen` memvalidasi input klien (`DepartmentValidator`/`PositionValidator`), menampilkan banner error dan error inline per-field (`fieldErrors`) bila backend mengembalikan HTTP `422` (mis. kode/nama duplikat).
- **Konfirmasi Hapus & Proteksi Relasi (`HTTP 422`)**: Menghapus data selalu melalui `showAdminDeleteConfirmDialog`. Jika backend menolak dengan `HTTP 422` karena masih direferensikan karyawan, `showAdminDeleteBlockedDialog` menampilkan pesan aktual dari backend dan menyediakan tombol langsung **"Nonaktifkan Departemen / Jabatan"** (`PUT status = Tidak Aktif`).

---

## 4. Implementasi RBAC

- Seluruh 4 layar CRUD dibungkus oleh `AdminGuardScaffold(user: widget.user, ...)`.
- Jika akun yang membuka layar bukan `role == 'admin'` (HR, Karyawan, maupun role tak dikenal), `AdminGuardScaffold` langsung menampilkan layar penolakan *"Akses Khusus Administrator"* dan **tidak** merender body, daftar, tombol tambah (FAB), maupun aksi edit/hapus.
- Backend tetap menegakkan middleware `role:admin` (`HTTP 403`) dan `ApiClient` menangani `401` (force logout) serta `403` secara terpusat.

---

## 5. Hasil Pengujian

| Perintah | Hasil | Keterangan |
| :--- | :--- | :--- |
| `dart format --output=none --set-exit-if-changed lib test` | **PASS** | `Formatted 76 files (0 changed)` |
| `flutter analyze` | **PASS** | `No issues found! (ran in 4.5s)` |
| `flutter test` | **PASS** | **94 / 94 All tests passed!** (seluruh 87 test lama + 7 test baru Tahap 6E.2) |

### Cakupan Pengujian Tahap 6E.2 (`test/tahap_6e2_test.dart`)
- Parsing `DepartmentModel` & `PositionModel` (termasuk `employees_count` & `isActive`).
- Validasi `DepartmentValidator` & `PositionValidator` (kosong, panjang maksimum, status valid).
- Parsing wrapped paginator (`current_page`, `last_page`, `per_page`, `total`, `hasPreviousPage`, `hasNextPage`).
- Fetch list, filter status (`status_departemen` & `status_jabatan`), create (`POST`), update (`PUT`), dan delete (`DELETE`).
- Penanganan HTTP `401` (trigger `onUnauthorized`), `403`, `422` (`fieldErrors`), dan `500`.
- Admin-only guard (`AdminGuardScaffold`) menolak HR & Karyawan.
- Widget test `AdminDepartmentsScreen` (pagination `Berikutnya`/`Sebelumnya`, filter status, konfirmasi hapus, dialog blokir `422` -> klik `Nonaktifkan Departemen` -> memanggil `PUT`).
- Widget test validasi form kosong + error inline `422` pada `DepartmentFormScreen` & `PositionFormScreen`, serta navigasi Tab **Master** pada `AdminShell` ke layar **Kelola Jabatan**.

> **Penegasan Jenis Pengujian**: Seluruh 94 pengujian otomatis dijalankan menggunakan **`MockClient`** (`package:http/testing.dart`). Pengujian **End-to-End (E2E)** langsung terhadap server Laravel (`http://192.168.1.157:8000/api`) dan database MySQL `presensi_prj` pada perangkat Android **belum dijalankan**.

---

## 6. Kendala & Keterbatasan

1. **Tumpang Tindih FAB dengan Pagination Bar (Telah Diperbaiki)**: Awalnya `AdminPaginationBar` diletakkan di bawah `Column` dalam `body`, sehingga `FloatingActionButton.extended` menutupi tombol `Berikutnya`. Dipindahkan ke slot `bottomNavigationBar` pada `AdminGuardScaffold` (dibungkus `SafeArea(top: false)`) agar Material 3 otomatis menempatkan FAB di atas pagination bar.
2. **Keterbatasan Filter Backend**: Sesuai hasil audit 6E.1, `GET /api/departments` dan `GET /api/positions` tidak mendukung parameter `search`, sehingga filter yang disediakan hanya filter status & pagination sesuai kontrak aktual API.

---

## 7. Fitur yang Belum Selesai (Sesuai Scope Tahap Berikutnya)

- **Tahap 6E.3**: CRUD Employees.
- **Tahap 6E.4**: CRUD Users & Role (`PATCH /api/users/{id}/status`).
- **Tahap 6E.5**: CRUD Work Locations.
- **Tahap 6E.6**: CRUD Work Schedules & Employee Work Schedules.
- **Tahap 6E.7**: CRUD Holidays & Employee Day-Offs.
- **Tahap 6E.8**: Activity Logs (Read-Only) & finalisasi navigasi `AdminShell`.
- **Tahap 6F**: Pengujian E2E perangkat Android + server Laravel & build APK release.
