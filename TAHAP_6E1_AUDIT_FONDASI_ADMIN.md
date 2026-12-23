# LAPORAN TAHAP 6E.1 — AUDIT & FONDASI MODUL ADMIN

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Scope**: Audit Read-Only 10 Modul Admin Backend Laravel + Audit & Perancangan Fondasi Frontend Flutter  
**Status Perubahan Kode**: **0 baris kode Flutter maupun Laravel diubah** (tahap murni audit, perencanaan, dan verifikasi regresi).

---

## 1. Hasil Audit Menyeluruh 10 Modul Admin (Backend Read-Only)

Seluruh audit dilakukan langsung terhadap `routes/api.php`, 10 Controller API (`app/Http/Controllers/Api/`), dan Model Eloquent terkait pada `C:\NewLaragon\laragonFresh\www\presensi-prj-api`.

| No | Modul | Controller & Primary Key | Operasi Tersedia | Format Paginator `GET index` | Soft/Status Nonaktif & Proteksi Hapus |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | **Users** | `UserController` (`id_user`) | `GET` list, `GET` show, `POST` store, `PUT/PATCH` update, `PATCH` status, `DELETE` destroy | Wrapped: `{ message, data: { current_page, last_page, total, data: [...] } }` (`per_page` default 15) | `status_user` (`Aktif`/`Tidak Aktif`); revoke Sanctum tokens saat nonaktif; cegah hapus/nonaktif/downgrade role diri sendiri; `QueryException` -> `422` |
| 2 | **Employees** | `EmployeeController` (`id_employee`) | `GET` list, `GET` show, `POST` store, `PUT/PATCH` update, `DELETE` destroy | **Root Paginator**: `{ current_page, last_page, total, data: [...] }` (`per_page` default 10) | `status_karyawan` (`Aktif`/`Tidak Aktif`); auto-sinkron `unit_kerja` dari `Department`; `QueryException` -> `422` (arahkan ke nonaktif) |
| 3 | **Departments** | `DepartmentController` (`id_department`) | `GET` list, `GET` show, `POST` store, `PUT/PATCH` update, `DELETE` destroy | Wrapped (`data` paginator, `per_page` default 15, include `employees_count`) | `status_departemen` (`Aktif`/`Tidak Aktif`); `QueryException` -> `422` bila masih dipakai |
| 4 | **Positions** | `PositionController` (`id_position`) | `GET` list, `GET` show, `POST` store, `PUT/PATCH` update, `DELETE` destroy | Wrapped (`data` paginator, `per_page` default 15, include `employees_count`) | `status_jabatan` (`Aktif`/`Tidak Aktif`); `QueryException` -> `422` bila masih dipakai |
| 5 | **Work Locations** | `WorkLocationController` (`id_location`) | `GET` list, `GET` show, `POST` store, `PUT/PATCH` update, `DELETE` destroy (+ `POST /locations/validate`) | **Non-paginated**: `{ data: [...] }` (default hanya aktif; kirim `?include_inactive=1` untuk Admin/HR melihat semua) | `status_lokasi` (`Aktif`/`Tidak Aktif`); `QueryException` -> `422` bila dipakai presensi |
| 6 | **Work Schedules** | `WorkScheduleController` (`id_schedule`) | `GET` list, `GET` show, `POST` store, `PUT/PATCH` update, `DELETE` destroy (+ `GET /my-schedule` karyawan) | Wrapped (`data` paginator, `per_page` default 15) | `status_jadwal` (`Aktif`/`Tidak Aktif`); `QueryException` -> `422` bila masih ditugaskan |
| 7 | **Employee Work Schedules** | `EmployeeWorkScheduleController` (`id`) | `GET` list, `GET` show, `POST` store, `PUT/PATCH` update, `DELETE` destroy | Wrapped (`data` paginator, `per_page` default 15) | Validasi anti-overlap rentang tanggal per karyawan (`hasOverlap` -> `422`); hard delete diizinkan |
| 8 | **Employee Day-Offs** | `EmployeeDayOffController` (`id_day_off`) | `GET` list, `GET` show, `POST` store, `PUT/PATCH` update, `DELETE` destroy | Wrapped (`data` paginator, `per_page` default 15) | Unik per `(id_employee, tanggal)` (`422` jika duplikat); mendukung `tipe_override` (`OFF`/`KERJA`); hard delete diizinkan |
| 9 | **Holidays** | `HolidayController` (`id_holiday`) | `GET` list, `GET` show, `POST` store, `PUT/PATCH` update, `DELETE` destroy | Wrapped (`data` paginator, `per_page` default 31) | `status_libur` (`Aktif`/`Tidak Aktif`); wajib `id_department` jika `berlaku_untuk == 'departemen'`; hard delete diizinkan |
| 10 | **Activity Logs** | `ActivityLogController` (`id_log`) | **`GET` list & `GET` show SAJA (Read-Only)** | Wrapped (`data` paginator, `per_page` default 20) | Immutable audit trail (tidak ada endpoint `POST`/`PUT`/`PATCH`/`DELETE`) |

---

## 2. Daftar Endpoint Aktual (Terverifikasi dari `routes/api.php`)

### Modul 1 — Users (`/api/users`)
- `GET /api/users` (Admin only)
- `POST /api/users` (Admin only)
- `GET /api/users/{id}` (Admin only)
- `PUT|PATCH /api/users/{id}` (Admin only)
- `PATCH /api/users/{id}/status` (Admin only)
- `DELETE /api/users/{id}` (Admin only)

### Modul 2 — Employees (`/api/employees`)
- `GET /api/employees` (Admin & HR)
- `GET /api/employees/{employee}` (Admin & HR)
- `POST /api/employees` (Admin only)
- `PUT|PATCH /api/employees/{employee}` (Admin only)
- `DELETE /api/employees/{employee}` (Admin only)

### Modul 3 — Departments (`/api/departments`)
- `GET /api/departments` (Admin & HR)
- `GET /api/departments/{id}` (Admin & HR)
- `POST /api/departments` (Admin only)
- `PUT|PATCH /api/departments/{id}` (Admin only)
- `DELETE /api/departments/{id}` (Admin only)

### Modul 4 — Positions (`/api/positions`)
- `GET /api/positions` (Admin & HR)
- `GET /api/positions/{id}` (Admin & HR)
- `POST /api/positions` (Admin only)
- `PUT|PATCH /api/positions/{id}` (Admin only)
- `DELETE /api/positions/{id}` (Admin only)

### Modul 5 — Work Locations (`/api/work-locations`)
- `GET /api/work-locations` (Semua role aktif; `?include_inactive=1` khusus Admin/HR)
- `GET /api/work-locations/{id}` (Semua role aktif; nonaktif hanya Admin/HR)
- `POST /api/work-locations` (Admin only)
- `PUT|PATCH /api/work-locations/{id}` (Admin only)
- `DELETE /api/work-locations/{id}` (Admin only)

### Modul 6 — Work Schedules (`/api/work-schedules`)
- `GET /api/work-schedules` (Admin & HR)
- `GET /api/work-schedules/{id}` (Admin & HR)
- `POST /api/work-schedules` (Admin only)
- `PUT|PATCH /api/work-schedules/{id}` (Admin only)
- `DELETE /api/work-schedules/{id}` (Admin only)

### Modul 7 — Employee Work Schedules (`/api/employee-work-schedules`)
- `GET /api/employee-work-schedules` (Admin & HR)
- `GET /api/employee-work-schedules/{id}` (Admin & HR)
- `POST /api/employee-work-schedules` (Admin only)
- `PUT|PATCH /api/employee-work-schedules/{id}` (Admin only)
- `DELETE /api/employee-work-schedules/{id}` (Admin only)

### Modul 8 — Employee Day-Offs (`/api/employee-day-offs`)
- `GET /api/employee-day-offs` (Semua role aktif; Karyawan otomatis scoping `id_employee` miliknya)
- `GET /api/employee-day-offs/{id}` (Semua role aktif; Karyawan `403` jika milik orang lain)
- `POST /api/employee-day-offs` (Admin only)
- `PUT|PATCH /api/employee-day-offs/{id}` (Admin only)
- `DELETE /api/employee-day-offs/{id}` (Admin only)

### Modul 9 — Holidays (`/api/holidays`)
- `GET /api/holidays` (Semua role aktif; Karyawan otomatis hanya `Aktif`)
- `GET /api/holidays/{id}` (Semua role aktif)
- `POST /api/holidays` (Admin only)
- `PUT|PATCH /api/holidays/{id}` (Admin only)
- `DELETE /api/holidays/{id}` (Admin only)

### Modul 10 — Activity Logs (`/api/activity-logs`)
- `GET /api/activity-logs` (Admin only)
- `GET /api/activity-logs/{id}` (Admin only)

---

## 3. Kontrak Request, Response, Filter, & Validasi per Modul

> **Penanganan Error Global Semua Endpoint**:  
> - `401 Unauthorized`: Token tidak ada/expired atau akun nonaktif (`active.user`).  
> - `403 Forbidden`: Role tidak diizinkan oleh middleware `role:...` atau kepemilikan resource tidak cocok.  
> - `404 Not Found`: ID resource tidak ditemukan (`find` -> 404 JSON atau `findOrFail` di `EmployeeController`).  
> - `422 Unprocessable Entity`: Validasi Laravel (`{ message, errors: { field: [...] } }`) atau aturan bisnis (self-deactivate, overlap jadwal, duplikat override, FK `QueryException`).  
> - `500 Internal Server Error`: Kesalahan server tak terduga.

### 3.1 Users
- **Filter `GET /api/users`**: `role` (`admin|hr|karyawan`), `status_user` (`Aktif|Tidak Aktif`), `search` (LIKE `username`, max 100), `page`, `per_page` (`1..100`, default 15).
- **Relasi Response**: `employee.department`, `employee.position`.
- **Payload `POST /api/users` (`201`)**:
  - `username`: required, string, max:50, unique(`users.username`)
  - `password`: required, string, min:6
  - `role`: required, in:`admin,hr,karyawan`
  - `id_employee`: nullable, int, exists(`employees.id_employee`), unique(`users.id_employee`). **Wajib diisi jika `role == 'karyawan'`** (`422` bila kosong).
  - `status_user`: sometimes, in:`Aktif,Tidak Aktif` (default `Aktif`)
- **Payload `PUT/PATCH /api/users/{id}` (`200`)**: semua field `sometimes` (`password` opsional/nullable, min:6 jika diisi). Proteksi: Admin tidak dapat menonaktifkan atau menurunkan role akun sendiri (`422`).
- **Payload `PATCH /api/users/{id}/status` (`200`)**: `{ "status_user": "Aktif" | "Tidak Aktif" }` (wajib; auto-hapus token Sanctum bila nonaktif).
- **Delete**: tidak boleh menghapus akun sendiri (`422`).

### 3.2 Employees
- **Filter `GET /api/employees`**: `id_department`, `id_position`, `status_karyawan` (`Aktif|Tidak Aktif`), `search` (LIKE `nama_karyawan` / `employee_code`, max 100), `page`, `per_page` (`1..100`, default 10).
- **Relasi Response**: `index` -> `department`, `position`; `show` -> `department`, `position`, `user:id_user,id_employee,username,role,status_user`.
- **Payload `POST /api/employees` (`201`) & `PUT/PATCH /api/employees/{id}` (`200`)**:
  - `employee_code`: required (`sometimes|required` di update), string, max:30, unique
  - `nama_karyawan`: required (`sometimes|required`), string, max:100
  - `jenis_kelamin`: nullable, in:`L,P`
  - `alamat`: nullable, string
  - `no_telepon`: nullable, string, max:20
  - `unit_kerja`: nullable, string, max:100 (auto-diisi dari `Department.nama_departemen` bila `id_department` diisi & `unit_kerja` kosong)
  - `id_department`: nullable, int, exists:`departments,id_department`
  - `id_position`: nullable, int, exists:`positions,id_position`
  - `tanggal_masuk`: nullable, date (`YYYY-MM-DD`)
  - `status_karyawan`: sometimes, in:`Aktif,Tidak Aktif`

### 3.3 Departments
- **Filter `GET /api/departments`**: `status_departemen` (`Aktif|Tidak Aktif`), `page`, `per_page` (`1..100`, default 15).
- **Response Field**: `id_department`, `kode_departemen`, `nama_departemen`, `deskripsi`, `status_departemen`, `employees_count`.
- **Payload Create (`201`) / Update (`200`)**:
  - `kode_departemen`: required, string, max:30, unique
  - `nama_departemen`: required, string, max:100, unique
  - `deskripsi`: nullable, string
  - `status_departemen`: sometimes, in:`Aktif,Tidak Aktif`

### 3.4 Positions
- **Filter `GET /api/positions`**: `status_jabatan` (`Aktif|Tidak Aktif`), `page`, `per_page` (`1..100`, default 15).
- **Response Field**: `id_position`, `kode_jabatan`, `nama_jabatan`, `level_jabatan`, `deskripsi`, `status_jabatan`, `employees_count`.
- **Payload Create (`201`) / Update (`200`)**:
  - `kode_jabatan`: required, string, max:30, unique
  - `nama_jabatan`: required, string, max:100, unique
  - `level_jabatan`: nullable, string, max:50
  - `deskripsi`: nullable, string
  - `status_jabatan`: sometimes, in:`Aktif,Tidak Aktif`

### 3.5 Work Locations
- **Filter `GET /api/work-locations`**: `include_inactive` (boolean `1`/`true`, hanya berlaku untuk Admin/HR). Non-paginated (`{ data: [...] }`).
- **Payload Create (`201`) / Update (`200`)**:
  - `nama_lokasi`: required, string, max:100
  - `alamat`: nullable, string
  - `latitude`: required, numeric, `-90..90`
  - `longitude`: required, numeric, `-180..180`
  - `radius_meter`: required, integer, `10..10000`
  - `status_lokasi`: sometimes, in:`Aktif,Tidak Aktif`

### 3.6 Work Schedules
- **Filter `GET /api/work-schedules`**: `tipe_jadwal` (`reguler|shift`), `status_jadwal` (`Aktif|Tidak Aktif`), `page`, `per_page` (`1..100`, default 15).
- **Payload Create (`201`) / Update (`200`)**:
  - `nama_jadwal`: required, string, max:100
  - `tipe_jadwal`: sometimes, in:`reguler,shift` (default `reguler`)
  - `jam_masuk`: required, format `H:i:s` (contoh `08:00:00`)
  - `jam_pulang`: required, format `H:i:s` (contoh `17:00:00`)
  - `toleransi_menit`: required, integer, `0..180`
  - `hari_kerja`: required, array, min:1; setiap elemen in:`Senin,Selasa,Rabu,Kamis,Jumat,Sabtu,Minggu`
  - `status_jadwal`: sometimes, in:`Aktif,Tidak Aktif` (default `Aktif`)

### 3.7 Employee Work Schedules
- **Filter `GET /api/employee-work-schedules`**: `id_employee`, `id_schedule`, `page`, `per_page` (`1..100`, default 15).
- **Relasi Response**: `employee`, `work_schedule` (snake_case serialization dari relasi `workSchedule`).
- **Payload Create (`201`)**:
  - `id_employee`: required, int, exists
  - `id_schedule`: required, int, exists
  - `berlaku_mulai`: required, date (`YYYY-MM-DD`)
  - `berlaku_sampai`: nullable, date, `after_or_equal:berlaku_mulai`
- **Payload Update (`200`)**: `id_schedule`, `berlaku_mulai`, `berlaku_sampai` (**catatan**: `id_employee` tidak dapat diubah pada endpoint update). Validasi anti-overlap berjalan di create & update (`422`).

### 3.8 Employee Day-Offs
- **Filter `GET /api/employee-day-offs`**: `id_employee` (Admin/HR), `tipe_override` (`OFF|KERJA`), `tanggal_mulai` (`YYYY-MM-DD`), `tanggal_selesai` (`YYYY-MM-DD`), `page`, `per_page` (`1..100`, default 15).
- **Relasi Response**: `employee`, `creator:id_user,username,role`.
- **Payload Create (`201`)**:
  - `id_employee`: required, int, exists
  - `tanggal`: required, date (`YYYY-MM-DD`), unik per karyawan
  - `tipe_override`: sometimes, in:`OFF,KERJA` (default `OFF`)
  - `alasan`: nullable, string, max:255
- **Payload Update (`200`)**: `tanggal`, `tipe_override`, `alasan` (`id_employee` tetap tidak diubah).

### 3.9 Holidays
- **Filter `GET /api/holidays`**: `tahun` (`2000..2100`), `bulan` (`1..12`), `status_libur` (`Aktif|Tidak Aktif`, Admin/HR), `page`, `per_page` (`1..100`, default 31).
- **Relasi Response**: `department`.
- **Payload Create (`201`) / Update (`200`)**:
  - `tanggal`: required, date (`YYYY-MM-DD`)
  - `nama_libur`: required, string, max:150
  - `jenis_libur`: sometimes, in:`Nasional,Cuti Bersama,Perusahaan`
  - `berlaku_untuk`: sometimes, in:`reguler,semua,departemen` (default `reguler`)
  - `id_department`: nullable, int, exists (**wajib jika `berlaku_untuk == 'departemen'`** -> `422` bila kosong)
  - `status_libur`: sometimes, in:`Aktif,Tidak Aktif`
  - `keterangan`: nullable, string

### 3.10 Activity Logs (Read-Only)
- **Filter `GET /api/activity-logs`**: `modul` (max 50), `aksi` (max 100), `id_user` (int), `role` (`admin|hr|karyawan`), `tanggal_mulai` (date), `tanggal_selesai` (date), `page`, `per_page` (`1..100`, default 20).
- **Response Field**: `id_log`, `id_user`, `role`, `aksi`, `modul`, `target_type`, `target_id`, `deskripsi`, `metadata` (JSON object/map nullable), `ip_address`, `user_agent`, `created_at`, `user: { id_user, username, role }`.

---

## 4. Matriks RBAC (Admin vs HR vs Karyawan)

| Modul / Fitur | Admin | HR | Karyawan |
| :--- | :---: | :---: | :---: |
| Users (CRUD + Status) | **CRUD Penuh** | Ditolak (`403`) | Ditolak (`403`) |
| Employees | **CRUD Penuh** | Read-Only (`GET`) | Ditolak (`403`) |
| Departments & Positions | **CRUD Penuh** | Read-Only (`GET`) | Ditolak (`403`) |
| Work Locations | **CRUD Penuh** (+ nonaktif) | Read-Only (+ nonaktif) | Read-Only (aktif saja) |
| Work Schedules & Assignments | **CRUD Penuh** | Read-Only (`GET`) | `/my-schedule` pribadi saja |
| Employee Day-Offs | **CRUD Penuh** | Read-Only (semua) | Read-Only (milik sendiri) |
| Holidays | **CRUD Penuh** | Read-Only (semua) | Read-Only (aktif saja) |
| Activity Logs | **Read-Only (`GET`)** | Ditolak (`403`) | Ditolak (`403`) |
| Monitoring & Laporan Presensi / Klasifikasi / Evaluasi | **Read-Only** (tanpa ekspor/classify) | Penuh + Ekspor CSV/PDF | Ditolak (`403`) |
| Presensi GPS (Check-In/Out), Pengajuan Izin/Sakit | **DILARANG** (`403`) | **DILARANG** (`403`) | **Aktif** |
| Approve/Reject Izin/Lembur, Recalculate, Classify NB | **DILARANG** (`403`) | **Aktif** | **DILARANG** (`403`) |

---

## 5. Relasi Antartabel

```mermaid
erDiagram
    departments ||--o{ employees : "id_department (nullable)"
    positions ||--o{ employees : "id_position (nullable)"
    departments ||--o{ holidays : "id_department (berlaku_untuk=departemen)"
    employees ||--o| users : "id_employee (unique, wajib utk role karyawan)"
    employees ||--o{ employee_work_schedules : "id_employee"
    work_schedules ||--o{ employee_work_schedules : "id_schedule"
    employees ||--o{ employee_day_offs : "id_employee"
    users ||--o{ employee_day_offs : "created_by"
    users ||--o{ activity_logs : "id_user"
    work_locations ||--o{ attendances : "id_location"
    employees ||--o{ attendances : "id_employee"
```

---

## 6. Fitur Backend yang Belum Tersedia (Tidak Boleh Diasumsikan)

1. **Tidak ada endpoint ringkasan dashboard khusus Admin** (mis. `/api/admin/dashboard-summary`): Beranda Admin tidak boleh mengarang angka statistik; hanya boleh menampilkan data aktual yang tersedia (lokasi geofence aktif, tautan cepat modul, atau ringkasan count dari endpoint yang benar-benar dipanggil jika diperlukan).
2. **Activity Logs bersifat strictly read-only**: Tidak ada endpoint `POST`/`PUT`/`DELETE` maupun ekspor CSV/PDF log aktivitas.
3. **`WorkLocationController@index` tidak memiliki pagination maupun parameter `search`/`status_lokasi`**: Hanya mendukung `?include_inactive=1`. Filter teks/status di layar lokasi kerja dapat dilakukan di sisi klien atas daftar yang sudah dimuat.
4. **`DepartmentController@index` & `PositionController@index` tidak memiliki parameter `search`**: Hanya mendukung `status_departemen`/`status_jabatan`, `page`, `per_page`.
5. **`HolidayController@index` tidak memiliki filter `jenis_libur`, `berlaku_untuk`, atau `id_department`**: Hanya mendukung `tahun`, `bulan`, `status_libur`, `page`, `per_page`.
6. **Mutasi `id_employee` pada `EmployeeWorkSchedule` & `EmployeeDayOff` tidak didukung saat `UPDATE`**: Form edit harus mengunci (read-only) pilihan karyawan untuk mencegah ketidaksinkronan dengan validasi backend.
7. **Tidak ada endpoint batch/bulk delete maupun reset password khusus terpisah**: Reset password user oleh Admin dilakukan melalui `PUT/PATCH /api/users/{id}` dengan mengisi field `password` (opsional).

---

## 7. Audit Struktur Frontend Flutter Saat Ini

Total 59 file Dart di bawah `lib/` dengan arsitektur terpisah rapi (`core/`, `models/`, `services/`, `state/`, `widgets/`, `screens/`):

- **Core yang Siap Pakai 100%**:
  - `ApiClient` (`lib/core/network/api_client.dart`): sudah mendukung `get`, `post`, `put`, `patch`, `delete`, `postMultipart`, `downloadBytes`, `extractList`, `extractPaginationMeta` (mendukung wrapped paginator, root paginator seperti `/employees`, dan root `meta`), `fieldErrors` untuk HTTP `422`, serta force-logout `401`.
  - `ApiConfig` (`lib/core/config/api_config.dart`): sudah memiliki base URL semua 10 modul (`usersUrl`, `employeesUrl`, `departmentsUrl`, `positionsUrl`, `workLocationsUrl`, `workSchedulesUrl`, `employeeWorkSchedulesUrl`, `employeeDayOffsUrl`, `holidaysUrl`, `activityLogsUrl`) — pada tahap 6E.2+ tinggal melengkapi helper detail URL `{id}` dan `/users/{id}/status`.
  - `AuthController` & `AuthGate` (`lib/state/auth_controller.dart`, `lib/main.dart`): routing RBAC 3 role eksplisit sudah stabil.
  - `AdminShell` (`lib/screens/shells/admin_shell.dart`): sudah aktif untuk Beranda (geofence kantor + pintasan read-only), Monitoring Read-Only (Rekap Presensi, Hasil Klasifikasi, Evaluasi Model, Laporan Presensi Read-Only, Laporan Klasifikasi Read-Only), dan Profil (+ Ubah Password & Logout); Tab Master Data & Activity Logs masih placeholder bertanda `Tahap 6E`.
- **Komponen Reusable yang Sudah Ada**:
  - `AppTheme`, `AppFormatters`, `AppLoadingView`, `AppErrorView`, `AppEmptyView`, `ProfilePanelView`, `PlaceholderTabView`.
  - `HrDirectoryService` (`fetchDepartments`, `fetchEmployees`) dapat dipakai ulang untuk dropdown filter/pilihan, atau dilengkapi method `fetchPositions`/`fetchWorkSchedules`.
- **Model Existing & Celah Field untuk CRUD Admin**:
  - `DepartmentModel` (`lib/models/department_model.dart`): **sudah lengkap** (`kode`, `nama`, `deskripsi`, `status`, `employeesCount`).
  - `WorkLocationModel` (`lib/models/work_location_model.dart`): **sudah lengkap** (`idLocation`, `namaLokasi`, `alamat`, `latitude`, `longitude`, `radiusMeter`, `statusLokasi`).
  - `WorkScheduleModel` (`lib/models/work_schedule_model.dart`): **sudah lengkap** (`namaJadwal`, `tipeJadwal`, `jamMasuk`, `jamPulang`, `toleransiMenit`, `hariKerja`, `statusJadwal`).
  - `HolidayModel` (`lib/models/holiday_model.dart`): **sudah lengkap** (`tanggal`, `namaLibur`, `jenisLibur`, `berlakuUntuk`, `idDepartment`, `departmentName`, `statusLibur`, `keterangan`).
  - `EmployeeModel` (`lib/models/employee_model.dart`): perlu dilengkapi field `jenisKelamin`, `alamat`, `tanggalMasuk`, dan `linkedUser` (`user` dari `show`).
  - `EmployeeDayOffModel` (`lib/models/work_schedule_model.dart`): perlu dilengkapi `idEmployee`, `employeeName`, `employeeCode`, `tipeOverride` (`OFF`/`KERJA`), dan `creatorName`.
  - **Model Baru yang Belum Ada**: `AdminUserModel` (atau perluasan `UserModel` agar memuat `employee` penuh & `statusUser`), `PositionModel`, `EmployeeWorkScheduleModel`, dan `ActivityLogModel`.

---

## 8. Rancangan Navigasi Admin (`AdminShell`)

`NavigationBar` Material 3 pada layar Android paling nyaman dengan **4 atau 5 tab utama** (agar label tidak terpotong di layar 360dp). Evaluasi menu yang diminta:

| Tab Bottom Nav (5 Tab) | Modul & Aksi di Dalamnya | Status Endpoint |
| :--- | :--- | :--- |
| **1. Beranda** | Ringkasan panel Admin, Lokasi Geofence Aktif (`GET /work-locations`), & pintasan cepat Monitoring Read-Only | Terverifikasi |
| **2. Master** | **Pengguna** (`/users`), **Karyawan** (`/employees`), **Departemen** (`/departments`), **Jabatan** (`/positions`), **Lokasi Kerja** (`/work-locations`) | Terverifikasi |
| **3. Operasional** | **Jadwal Kerja** (`/work-schedules`), **Penempatan Jadwal Karyawan** (`/employee-work-schedules`), **Hari Libur / Override Karyawan** (`/employee-day-offs`), **Hari Libur Nasional/Perusahaan** (`/holidays`) | Terverifikasi |
| **4. Monitoring** | **Monitoring Presensi & Rekap (Read-Only)**, **Hasil Klasifikasi & Evaluasi Model (Read-Only)**, **Laporan Presensi & Klasifikasi (Read-Only)**, dan **Activity Logs** (`/activity-logs`) | Terverifikasi |
| **5. Profil** | Informasi Akun Admin, **Ubah Password** (`PUT /profile/password`), & Logout (`POST /logout`) | Terverifikasi |

> **Catatan Kompatibilitas Test Lama**: `widget_test.dart` saat ini menguji `AdminShell` dengan tab `Beranda`, `Master`, `Monitoring`, `Profil` (4 tab). Menambahkan tab ke-5 `Operasional` di `AdminShell` tetap aman sepanjang label `Beranda`, `Master`, `Monitoring`, dan `Profil` dipertahankan utuh; atau seluruh 4 modul Operasional + Activity Logs dapat diorganisasi rapi dalam tab `Master` (2 seksi: Master Data & Konfigurasi Operasional) dan `Monitoring` (termasuk Activity Logs). Pada Tahap 6E.2 kita akan memverifikasi bahwa semua test `AdminShell` lama tetap lulus 100%.

---

## 9. Rancangan Arsitektur Fondasi Frontend (Modular — Tanpa Monolith)

Prinsip: **1 domain = 1 service fokus + 1 pasang layar daftar/form** (bukan satu service/layar raksasa).

1. **Komponen Shared Admin Reusable (`lib/widgets/admin/`)**:
   - `admin_crud_dialogs.dart`: Dialog konfirmasi hapus standar (`showAdminDeleteConfirmDialog`, menampilkan pesan konsekuensi & saran nonaktif saat `422`), status badge aktif/nonaktif (`AdminStatusBadge`), dan helper snackbar sukses/error.
   - `admin_pagination_bar.dart`: Komponen pagination terpusat (`Hal. X / Y`, `Total N data`, tombol `Sebelumnya` & `Berikutnya`) untuk dipakai seluruh 9 modul ber-paginator.
   - `admin_guard_scaffold.dart`: Pembungkus penjaga RBAC (`if (!user.isAdmin)` tampilkan kartu `Akses Khusus Administrator`).
2. **Models (`lib/models/`)**:
   - Reuse & perluas: `DepartmentModel`, `WorkLocationModel`, `WorkScheduleModel`, `HolidayModel`, `EmployeeModel`, `EmployeeDayOffModel`.
   - Tambah baru: `position_model.dart`, `admin_user_model.dart`, `employee_work_schedule_model.dart`, `activity_log_model.dart`.
3. **Services Terpisah (`lib/services/admin/`)** — seluruhnya memakai `ApiClient` terpusat:
   - `admin_organization_service.dart` (Departments + Positions)
   - `admin_employee_service.dart` (Employees CRUD)
   - `admin_user_service.dart` (Users CRUD + `PATCH /status`)
   - `admin_work_location_service.dart` (WorkLocations CRUD + `include_inactive=1`)
   - `admin_schedule_service.dart` (WorkSchedules + EmployeeWorkSchedules CRUD)
   - `admin_calendar_service.dart` (Holidays + EmployeeDayOffs CRUD)
   - `admin_activity_log_service.dart` (ActivityLogs Read-Only)
4. **Form Create/Update & Validasi**:
   - Setiap form memvalidasi aturan backend di klien (`required`, `maxLength`, `min:6` password, koordinat `-90..90` & `-180..180`, `radius_meter 10..10000`, `toleransi_menit 0..180`, `hari_kerja.isNotEmpty`, `berlaku_sampai >= berlaku_mulai`, `id_department` wajib saat `berlaku_untuk == 'departemen'`, `id_employee` wajib saat `role == 'karyawan'`) sekaligus menampilkan `fieldErrors` dari HTTP `422` Laravel secara inline/banner!

---

## 10. Urutan Implementasi Aman Tahap 6E.2 – 6E.8

Diurutkan berdasarkan dependensi foreign key sehingga saat menguji modul anak, master data induknya sudah dapat dikelola langsung dari aplikasi:

| Sub-Tahap | Fokus Modul | Dependensi |
| :--- | :--- | :--- |
| **Tahap 6E.2** | Fondasi Shared Admin UI (`admin_crud_dialogs`, `admin_pagination_bar`, `admin_guard_scaffold`, `ApiConfig` detail URLs) + **CRUD Departments & Positions** | Independen (induk Employees & Holidays) |
| **Tahap 6E.3** | **CRUD Employees** (integrasi dropdown Departemen & Jabatan, sinkronisasi `unit_kerja`, penanganan proteksi delete `422` -> nonaktif) | Bergantung pada 6E.2 |
| **Tahap 6E.4** | **CRUD Users & Role** (tautan `id_employee`, validasi role `karyawan`, toggle `PATCH /status`, proteksi akun sendiri) | Bergantung pada 6E.3 |
| **Tahap 6E.5** | **CRUD Work Locations** (`include_inactive=1`, validasi lat/lng & radius `10..10000` m, opsi ambil koordinat GPS perangkat opsional via `LocationService`) | Independen |
| **Tahap 6E.6** | **CRUD Work Schedules & Employee Work Schedules** (`H:i:s` picker, multi-pilih `hari_kerja`, validasi anti-overlap rentang tanggal) | Bergantung pada 6E.3 |
| **Tahap 6E.7** | **CRUD Holidays & Employee Day-Offs** (scope `reguler`/`semua`/`departemen` + `id_department`, override `OFF`/`KERJA`, validasi duplikat tanggal) | Bergantung pada 6E.2 & 6E.3 |
| **Tahap 6E.8** | **Activity Logs (Read-Only)** + Finalisasi Navigasi `AdminShell` + Uji Regresi Lengkap Modul Admin | Seluruh modul 6E.2–6E.7 sudah menghasilkan log aktivitas |

---

## 11. Hasil Pengujian Regresi (Tanpa Modifikasi Kode)

| Perintah | Hasil | Keterangan |
| :--- | :--- | :--- |
| `dart format --output=none --set-exit-if-changed lib test` | **PASS** | `Formatted 66 files (0 changed)` |
| `flutter analyze` | **PASS** | `No issues found! (ran in 5.8s)` |
| `flutter test` | **PASS** | **87 / 87 All tests passed!** |

---

## 12. Risiko & Catatan yang Perlu Diperhatikan

1. **Perbedaan Format Paginator `Employees` vs 8 Modul Lain**: `GET /api/employees` memakai root paginator (tanpa wrapper `message`/`data`), sedangkan 8 modul lainnya memakai wrapped paginator `{ message, data: { current_page, data: [...] } }`, dan `WorkLocations` non-paginated. `ApiClient.extractList()` & `extractPaginationMeta()` sudah menangani ketiganya — namun tetap wajib diuji unit test per service.
2. **Format Waktu `WorkSchedule` (`H:i:s`)**: Backend memvalidasi `date_format:H:i:s` (wajib menyertakan detik `:00`, contoh `08:00:00`), bukan `H:i`. Konverter dari `TimeOfDay` di Flutter harus selalu memformat `HH:mm:00`.
3. **Proteksi FK pada Delete (`HTTP 422`)**: Menghapus User/Employee/Department/Position/WorkLocation/WorkSchedule yang sudah memiliki riwayat relasi akan mengembalikan `HTTP 422` dengan pesan rekomendasi untuk mengubah status menjadi `Tidak Aktif`. UI konfirmasi hapus harus secara eksplisit menginformasikan opsi nonaktifkan saat error `422` terjadi.
4. **Revokasi Token Saat Nonaktif User**: Menonaktifkan user (`status_user = Tidak Aktif`) langsung menghapus seluruh token Sanctum user tersebut di backend; Admin sendiri diblokir oleh backend agar tidak bisa mengunci diri sendiri.
5. **E2E Belum Dijalankan**: Seluruh 87 test yang lulus masih menggunakan `MockClient`; uji E2E menyeluruh terhadap server Laravel dan perangkat Android dijadwalkan setelah modul Admin selesai (Tahap 6F).
