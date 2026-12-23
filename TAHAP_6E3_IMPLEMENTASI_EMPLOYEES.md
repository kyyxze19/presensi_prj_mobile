# LAPORAN IMPLEMENTASI TAHAP 6E.3 — CRUD EMPLOYEES

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Scope**: Frontend Flutter Only — CRUD Data Karyawan (`AdminEmployeesScreen`, `EmployeeFormScreen`, `AdminEmployeeService`), Integrasi Departemen & Jabatan, serta Aktivasi Navigasi `AdminShell`  
**Backend & Database**: **READ-ONLY** (tidak ada perubahan pada controller, route, model, migration, seeder Laravel, maupun database MySQL).

---

## 1. File Baru & File yang Diubah

### File Baru
- `lib/services/admin/admin_employee_service.dart` — `AdminEmployeeService` terpisah (modular, tidak monolith) untuk seluruh operasi CRUD `/api/employees` melalui `ApiClient` terpusat + helper `isRelationDeleteConstraint()`.
- `lib/screens/admin/employee_form_screen.dart` — `EmployeeFormScreen` (form tambah & edit karyawan dengan dropdown Departemen & Jabatan, sinkronisasi `unit_kerja`, date picker `tanggal_masuk`, validasi klien, dan error inline HTTP `422`).
- `lib/screens/admin/admin_employees_screen.dart` — `AdminEmployeesScreen` (daftar karyawan, search nama/kode, filter departemen/jabatan/status, pagination, detail bottom sheet beserta `linkedUser`, serta hapus/nonaktif).
- `test/tahap_6e3_test.dart` — Unit & widget test Tahap 6E.3.
- `TAHAP_6E3_IMPLEMENTASI_EMPLOYEES.md` — Laporan implementasi Tahap 6E.3 ini.

### File Diubah
- `lib/core/config/api_config.dart` — Menambahkan helper `employeeDetailUrl(int id)` (`/api/employees/{id}`).
- `lib/models/employee_model.dart` — Memperkaya `EmployeeModel` secara backward-compatible dengan `jenisKelamin`, `alamat`, `tanggalMasuk`, `linkedUser` (`EmployeeLinkedUserModel`), getter `isActive` & `jenisKelaminLabel`, serta `EmployeeValidator` tanpa merusak penggunaan pada modul HR.
- `lib/screens/admin/admin_screens.dart` — Mengekspor `admin_employees_screen.dart` dan `employee_form_screen.dart`.
- `lib/screens/shells/admin_shell.dart` — Injeksi opsional `AdminEmployeeService`, mengaktifkan menu **Data Karyawan** pada tab **Master** (menghapus badge placeholder `Tahap 6E`).
- `lib/main.dart` — Menyediakan `sharedAdminEmployeeService` pada `AuthGate` untuk `AdminShell`.

---

## 2. Endpoint yang Digunakan

| Operasi | Method & Endpoint | Parameter / Payload |
| :--- | :--- | :--- |
| Daftar Karyawan | `GET /api/employees` | Query: `id_department?`, `id_position?`, `status_karyawan?`, `search?`, `page`, `per_page` |
| Detail Karyawan | `GET /api/employees/{employee}` | Mengembalikan `department`, `position`, dan `user` (`linkedUser`) |
| Tambah Karyawan | `POST /api/employees` | `{ employee_code, nama_karyawan, jenis_kelamin?, alamat?, no_telepon?, unit_kerja?, id_department?, id_position?, tanggal_masuk?, status_karyawan }` |
| Edit Karyawan | `PUT /api/employees/{employee}` | Payload parsial/penuh field aktual (mengikuti kontrak `EmployeeController@update`) |
| Hapus Karyawan | `DELETE /api/employees/{employee}` | Hapus data; `HTTP 422` bila memiliki riwayat presensi/rekap -> tawarkan Nonaktifkan |
| Opsi Dropdown | `GET /api/departments?per_page=100` & `GET /api/positions?per_page=100` | Melalui `AdminOrganizationService` (tanpa asumsi parameter `search`) |

---

## 3. Implementasi CRUD & Penanganan Root Paginator

- **Penanganan Root Paginator**: Berbeda dari endpoint Departemen/Jabatan yang memakai wrapper `{ message, data: { current_page, data: [...] } }`, `GET /api/employees` mengembalikan **root paginator** `{ current_page, last_page, per_page, total, data: [...] }`. `AdminEmployeeService.fetchEmployees()` memanfaatkan `ApiClient.extractList()` dan `ApiClient.extractPaginationMeta()` yang membaca langsung dari root JSON tanpa mengasumsikan wrapper `message.data`.
- **Pencarian & Filter**: `AdminEmployeesScreen` menyediakan kolom pencarian (`search` untuk nama karyawan atau `employee_code`), dropdown filter Departemen (`id_department`), dropdown filter Jabatan (`id_position`), chip filter Status (`Semua`, `Aktif`, `Tidak Aktif`), serta tombol Reset. Setiap perubahan filter/pencarian selalu mengembalikan pagination ke halaman 1.
- **Detail Karyawan**: Memanggil `GET /api/employees/{id}` untuk menampilkan seluruh atribut karyawan termasuk informasi akun pengguna tertaut (`linkedUser`: `username`, `role`, `status_user`), dengan penanganan bersih saat `404`/`403`.
- **Penanganan Hapus & HTTP 422**: Tidak mengasumsikan semua HTTP `422` adalah kendala relasi. `AdminEmployeeService.isRelationDeleteConstraint()` memeriksa pesan aktual dari backend (`riwayat`, `relasi`, `digunakan`, `tidak aktif`, `nonaktif`, `rekapitulasi`) sebelum menampilkan `showAdminDeleteBlockedDialog` dengan opsi satu-klik **"Nonaktifkan Karyawan"** (`PUT status_karyawan: "Tidak Aktif"`). Jika HTTP `422` non-relasi atau `403`/`500`, pesan error ditampilkan langsung via SnackBar.

---

## 4. Integrasi Departemen, Jabatan & Konsistensi `unit_kerja`

- `EmployeeFormScreen` memuat daftar Departemen & Jabatan dari `AdminOrganizationService` (`GET /api/departments` dan `GET /api/positions`).
- Kedua dropdown menampilkan nama (`namaDepartemen` / `namaJabatan`), menyediakan pilihan kosong (`— Tidak dipilih —` / `null`) karena keduanya nullable, menangani kondisi daftar kosong tanpa crash, mempertahankan nilai ID eksisting saat mode edit, dan **selalu mengirim integer ID** (`id_department`, `id_position`) — tidak pernah mengirim nama sebagai ID.
- **Konsistensi `unit_kerja`**: Ketika `id_department` dipilih, form menampilkan panel informasi *"Unit Kerja otomatis disinkronkan dengan departemen terpilih: `<Nama Departemen>`"* dan tidak mengirim nilai `unit_kerja` manual yang bertentangan (`unit_kerja: null` saat create dan tidak dikirim saat update agar mekanisme auto-sinkronisasi backend bekerja utuh). Jika departemen tidak dipilih (`null`), field manual `Unit Kerja (Opsional)` tetap tersedia.

---

## 5. Implementasi RBAC

- Baik `AdminEmployeesScreen` maupun `EmployeeFormScreen` dibungkus `AdminGuardScaffold(user: widget.user, ...)`.
- Role selain `admin` (HR, Karyawan, maupun role tak dikenal) langsung diblokir dengan tampilan *"Akses Khusus Administrator"* tanpa merender tombol Tambah, Edit, Hapus, maupun form.
- Seluruh fitur HR yang menggunakan `EmployeeModel` (`HrDirectoryService`, monitoring, laporan) tetap kompatibel 100%.

---

## 6. Hasil Pengujian

| Perintah | Hasil | Keterangan |
| :--- | :--- | :--- |
| `dart format --output=none --set-exit-if-changed lib test` | **PASS** | `Formatted 80 files (0 changed)` |
| `flutter analyze` | **PASS** | `No issues found! (ran in 4.5s)` |
| `flutter test` | **PASS** | **101 / 101 All tests passed!** (seluruh 94 test lama + 7 test baru Tahap 6E.3) |

### Cakupan Pengujian Tahap 6E.3 (`test/tahap_6e3_test.dart`)
- Parsing `EmployeeModel` lengkap termasuk `department`, `position`, `jenis_kelamin`, `alamat`, `tanggal_masuk`, dan `linkedUser`.
- Validasi `EmployeeValidator` (kode wajib/max 30, nama wajib/max 100, gender `L`/`P`, telepon max 20, tanggal `YYYY-MM-DD`, status `Aktif`/`Tidak Aktif`).
- Parsing **root paginator** (`current_page`, `last_page`, `per_page`, `total`, `data[]` tanpa wrapper `message`).
- Query filter (`id_department`, `id_position`, `status_karyawan`, `search`, `page`), detail (`linkedUser`), create (`id_department` & `id_position` integer + `unit_kerja: null` saat dept dipilih), update, dan delete.
- Penanganan HTTP `401` (`onUnauthorized`), `403`, `404`, `422` (`fieldErrors` serta pemisahan `isRelationDeleteConstraint` true vs false), dan `500`.
- Admin-only guard menolak HR & Karyawan pada layar daftar dan form.
- Widget test `EmployeeFormScreen` (validasi kosong, dropdown Departemen & Jabatan, info sinkronisasi unit kerja, payload ID).
- Widget test `AdminEmployeesScreen` & navigasi Tab **Master** pada `AdminShell` (pagination, search, detail `linkedUser`, filter status, hapus ditolak `422` -> klik `Nonaktifkan Karyawan`).

> **Penegasan Jenis Pengujian**: Seluruh 101 pengujian otomatis dijalankan menggunakan **`MockClient`** (`package:http/testing.dart`). Pengujian **End-to-End (E2E)** langsung terhadap server Laravel (`http://192.168.1.157:8000/api`) dan perangkat Android **belum dijalankan**.

---

## 7. Kendala & Keterbatasan

1. **Lazy Rendering `ListView` pada Widget Test Form**: Viewport default `800x600` pada widget test belum merender tombol submit di bagian bawah `EmployeeFormScreen` sebelum di-scroll; diselesaikan dengan mengatur ukuran viewport uji (`800x1400`) + `addTearDown(tester.view.reset)`.
2. **Batas Opsi Dropdown (`per_page=100`)**: Jika di masa depan jumlah departemen/jabatan melebihi 100, dropdown dapat ditingkatkan menjadi paginated selector; saat ini sudah aman dan mempertahankan ID eksisting saat edit.

---

## 8. Fitur yang Belum Selesai (Tahap Berikutnya)

- **Tahap 6E.4**: CRUD Users & Role (`PATCH /api/users/{id}/status`).
- **Tahap 6E.5**: CRUD Work Locations.
- **Tahap 6E.6**: CRUD Work Schedules & Employee Work Schedules.
- **Tahap 6E.7**: CRUD Holidays & Employee Day-Offs.
- **Tahap 6E.8**: Activity Logs (Read-Only) & finalisasi navigasi `AdminShell`.
- **Tahap 6F**: Pengujian E2E perangkat Android + server Laravel & build APK release.
