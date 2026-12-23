# LAPORAN IMPLEMENTASI TAHAP 6E.4 — CRUD USERS & ROLE

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Scope**: Frontend Flutter Only — Pengelolaan Akun Pengguna, Role, Status Akun, Reset Password, Relasi Karyawan, Proteksi Akun Sendiri, & Integrasi `AdminShell`  
**Backend & Database**: **READ-ONLY** (tidak ada perubahan pada controller, route, model, migration, seeder Laravel, maupun database MySQL).

---

## 1. File Baru & File yang Diubah

### File Baru
- `lib/models/admin_user_model.dart` — Model khusus `AdminUserModel` (terpisah dari `UserModel` agar tidak memengaruhi `AuthController`/profil/role) dan `AdminUserValidator`.
- `lib/services/admin/admin_user_service.dart` — `AdminUserService` modular untuk operasi `GET`/`POST`/`PUT`/`PATCH status`/`DELETE` melalui `ApiClient` terpusat + helper `isRelationDeleteConstraint()`.
- `lib/screens/admin/user_form_screen.dart` — `UserFormScreen` (tambah akun, edit akun, reset password opsional, konfirmasi password di UI, dropdown karyawan bebas duplikat, proteksi edit akun sendiri, error inline HTTP `422`).
- `lib/screens/admin/admin_users_screen.dart` — `AdminUsersScreen` (daftar akun, search username, filter role & status, pagination, detail bottom sheet, toggle status dengan dialog konfirmasi revokasi token Sanctum, dan hapus akun).
- `test/tahap_6e4_test.dart` — Suite pengujian unit & widget Tahap 6E.4.
- `TAHAP_6E4_IMPLEMENTASI_USERS.md` — Laporan implementasi Tahap 6E.4 ini.

### File Diubah
- `lib/core/config/api_config.dart` — Menambahkan helper `userDetailUrl(int id)` (`/api/users/{id}`) dan `userStatusUrl(int id)` (`/api/users/{id}/status`).
- `lib/screens/admin/admin_screens.dart` — Mengekspor `admin_users_screen.dart` dan `user_form_screen.dart`.
- `lib/screens/shells/admin_shell.dart` — Injeksi opsional `AdminUserService` dan mengaktifkan menu **Akun Pengguna & Role** pada Tab **Master** (menghapus badge placeholder `Tahap 6E`).
- `lib/main.dart` — Menyediakan `sharedAdminUserService` di `AuthGate` untuk `AdminShell`.

---

## 2. Endpoint yang Digunakan

| Operasi | Method & Endpoint | Parameter / Payload |
| :--- | :--- | :--- |
| Daftar Akun | `GET /api/users` | Query: `role?` (`admin`\|`hr`\|`karyawan`), `status_user?` (`Aktif`\|`Tidak Aktif`), `search?` (username), `page`, `per_page` (wrapped paginator) |
| Detail Akun | `GET /api/users/{id}` | Mengembalikan `employee.department` & `employee.position` (tanpa password) |
| Tambah Akun | `POST /api/users` | `{ username, password (min:6), role, id_employee?, status_user }` |
| Edit Akun / Reset Password | `PUT /api/users/{id}` | `{ username?, password? (hanya dikirim bila diisi), role?, id_employee?, status_user? }` |
| Aktivasi / Nonaktifkan Akun | `PATCH /api/users/{id}/status` | `{ status_user: "Aktif" | "Tidak Aktif" }` (nonaktif otomatis hapus token Sanctum di backend) |
| Hapus Akun | `DELETE /api/users/{id}` | Hapus akun; jika `HTTP 422` karena relasi, tawarkan Nonaktifkan |

---

## 3. Implementasi CRUD & Integrasi Data Karyawan

- **Daftar, Search, Filter & Pagination**: `AdminUsersScreen` mendukung pencarian `username`, filter `role` (`Semua`, `Admin`, `HR`, `Karyawan`), filter `status_user` (`Semua`, `Aktif`, `Tidak Aktif`), tombol Reset, `RefreshIndicator`, `AppLoadingView`/`AppErrorView`/`AppEmptyView`, dan `AdminPaginationBar` pada `bottomNavigationBar`.
- **Integrasi Karyawan (`EmployeeModel` & `AdminEmployeeService`)**:
  - `UserFormScreen` memuat karyawan via `AdminEmployeeService.fetchEmployees(perPage: 100)` dan pengguna eksisting via `AdminUserService.fetchUsers(perPage: 100)`.
  - Dropdown menampilkan `employee_code` & `nama_karyawan` (`emp.displayLabel`) dan mengirim integer `id_employee` (tidak pernah mengirim nama).
  - Untuk role `admin` dan `hr`, tersedia pilihan kosong (`null`); untuk role `karyawan`, validasi mewajibkan `id_employee` terisi.
  - Karyawan yang sudah tertaut ke akun pengguna lain otomatis disaring dari pilihan baru, sedangkan pada mode edit relasi `id_employee` yang sudah dimiliki akun tersebut tetap dipertahankan.

---

## 4. Proteksi Akun Sendiri, Pengelolaan Status & Keamanan Password

- **Proteksi Akun Sendiri (`item.idUser == widget.user.idUser`)**:
  - Kartu akun milik Admin yang sedang login ditandai badge **`Akun Anda`**.
  - Tombol **Nonaktifkan** dan **Hapus** dinonaktifkan pada akun sendiri (di kartu maupun detail bottom sheet).
  - Pada `UserFormScreen` mode edit akun sendiri, banner *"Proteksi Akun Sendiri"* ditampilkan serta dropdown **Role** dan **Status Akun** dikunci agar Admin tidak menurunkan role atau menonaktifkan dirinya sendiri.
  - Penolakan `HTTP 422` dari backend tetap ditampilkan utuh tanpa upaya bypass.
- **Pengelolaan Status Akun (`PATCH /api/users/{id}/status`)**:
  - Setiap perubahan status melalui dialog konfirmasi yang secara eksplisit mengingatkan bahwa menonaktifkan akun akan **otomatis menghapus seluruh token login (Sanctum)** pengguna tersebut.
  - Daftar langsung di-refresh setelah sukses dan menampilkan notifikasi hasil.
- **Keamanan Password**:
  - Password **tidak pernah** disimpan pada `AdminUserModel`, tidak pernah ditampilkan di daftar/detail, dan tidak pernah di-prefill pada form edit.
  - Tersedia field **Konfirmasi Password** (hanya untuk validasi UI; key `password_confirmation` **tidak dikirim** ke backend).
  - Pada mode edit, jika Admin mengosongkan kolom password baru, key `'password'` **tidak dikirim** pada payload `PUT /api/users/{id}`.

---

## 5. Implementasi RBAC

- Baik `AdminUsersScreen` maupun `UserFormScreen` dibungkus `AdminGuardScaffold(user: widget.user, ...)`.
- Akun non-Admin (HR, Karyawan, maupun role tak dikenal) langsung melihat penolakan *"Akses Khusus Administrator"* tanpa tombol Tambah/Edit/Status/Hapus.
- `UserModel` lama dan `AuthController` tidak diubah sedikit pun sehingga sistem autentikasi 3 role tetap stabil 100%.

---

## 6. Hasil Pengujian

| Perintah | Hasil | Keterangan |
| :--- | :--- | :--- |
| `dart format --output=none --set-exit-if-changed lib test` | **PASS** | `Formatted 85 files (0 changed)` |
| `flutter analyze` | **PASS** | `No issues found! (ran in 4.6s)` |
| `flutter test` | **PASS** | **108 / 108 All tests passed!** (seluruh 101 test lama + 7 test baru Tahap 6E.4) |

### Cakupan Pengujian Tahap 6E.4 (`test/tahap_6e4_test.dart`)
- Parsing `AdminUserModel` lengkap beserta relasi `employee`, `department`, dan `position`.
- Validasi `AdminUserValidator` (username, password wajib/opsional min 6, konfirmasi password, karyawan wajib `id_employee`, admin/hr boleh `null`).
- Parsing wrapped paginator `GET /api/users`, filter `role`, filter `status_user`, dan `search` username.
- Create akun `admin`, `hr`, dan `karyawan` dengan `id_employee`.
- Update username/role **tanpa** mengirim key `password`; reset password mengirim `password` tanpa `password_confirmation`.
- `PATCH /api/users/{id}/status` dan `DELETE /api/users/{id}`.
- Penanganan HTTP `401`, `403`, `404`, `422` (self-protection & validasi), dan `500`.
- Admin-only guard menolak HR & Karyawan.
- Widget test `UserFormScreen` (validasi karyawan tanpa `id_employee`, penyaringan karyawan yang sudah tertaut akun lain, proteksi edit akun sendiri).
- Widget test `AdminUsersScreen` & navigasi Tab **Master** pada `AdminShell` (badge `Akun Anda`, dialog konfirmasi revokasi token Sanctum -> `PATCH /status`, pagination, filter role).

> **Penegasan Jenis Pengujian**: Seluruh 108 pengujian otomatis dijalankan menggunakan **`MockClient`** (`package:http/testing.dart`). Pengujian **End-to-End (E2E)** langsung terhadap server Laravel (`http://192.168.1.157:8000/api`) dan perangkat Android **belum dijalankan**.

---

## 7. Keterbatasan & Catatan

1. **Batas Cakupan Penyaringan Karyawan Tertaut di Klien (`per_page=100`)**: Karena `GET /api/employees` (index) tidak menyertakan relasi `user` dan tidak ada endpoint khusus "unlinked employees", penyaringan klien pada `UserFormScreen` memanfaatkan `GET /api/users?per_page=100`. Jika jumlah user melebihi 100, validasi `unique:users,id_employee` (`HTTP 422`) di backend tetap menjadi pengaman otoritatif dan pesannya ditampilkan langsung pada field `id_employee`.
2. **Tahap Berikutnya (Belum Dikerjakan Sesuai Batas Scope)**:
   - Tahap 6E.5: CRUD Work Locations.
   - Tahap 6E.6: CRUD Work Schedules & Employee Work Schedules.
   - Tahap 6E.7: CRUD Holidays & Employee Day-Offs.
   - Tahap 6E.8: Activity Logs (Read-Only) & Finalisasi `AdminShell`.
   - Tahap 6F: E2E Testing & Release APK.
