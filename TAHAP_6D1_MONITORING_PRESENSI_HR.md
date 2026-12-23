# LAPORAN TAHAP 6D.1 — IMPLEMENTASI MONITORING PRESENSI HARIAN HR

**Project:** Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Fokus:** Frontend Flutter (Backend Laravel hanya digunakan sebagai referensi read-only; tidak ada perubahan pada Laravel maupun database MySQL)  
**Status Teknis Frontend:** Selesai pada level implementasi & pengujian otomatis (`flutter analyze` 0 issues, `68/68` Flutter tests lulus menggunakan `MockClient`; uji E2E langsung terhadap server Laravel & perangkat Android fisik belum dijalankan dalam sesi ini).

---

## 1. Hasil Audit Awal

Audit pada `HrShell`, `AttendanceService`, `AttendanceModel`, `ApiClient`, `ApiConfig`, serta referensi read-only controller backend (`AttendanceController`, `DepartmentController`, `EmployeeController`) menghasilkan temuan berikut:

1. **Endpoint Monitoring (`GET /api/attendances` & `GET /api/attendances/{id}`)**
   - Backend memuat eager relation `['employee.department', 'employee.position', 'location', 'overtimeRecord']`.
   - Parameter filter yang **benar-benar didukung backend** pada `GET /api/attendances`:
     - `tanggal_mulai` (`YYYY-MM-DD`)
     - `tanggal_selesai` (`YYYY-MM-DD`)
     - `status_kehadiran` (`Hadir`, `Terlambat`, `Izin`, `Sakit`, `Alpha`)
     - `id_department` (khusus `admin` & `hr`)
     - `id_employee` (khusus `admin` & `hr`)
     - `page`, `per_page` (`1..100`, default `15`)
   - **Temuan penting:**
     - `GET /api/attendances` **tidak mendukung** parameter `search` secara langsung dan **tidak mengembalikan** objek ringkasan statistik `summary` atau jumlah `"Belum Presensi"` dari server.
     - Pencarian karyawan berdasarkan nama atau kode karyawan (`search`) didukung pada endpoint **`GET /api/employees`** (beserta filter `id_department` dan `status_karyawan`, mengembalikan root paginator `{ current_page, last_page, total, data: [...] }`).
     - Daftar departemen tersedia melalui **`GET /api/departments`** (mengembalikan paginator di dalam `data`).

2. **Kesenjangan Frontend Sebelum 6D.1**
   - `AttendanceModel` belum mem-parsing relasi `employee` (`nama_karyawan`, `employee_code`, `department`, `position`) dan detail `overtime_record` (`durasi_potensi_menit`, `durasi_disetujui_menit`, `catatan_admin/catatan_hr`).
   - `AttendanceService.fetchAttendanceHistory()` belum menerima parameter eksplisit `tanggalMulai`, `tanggalSelesai`, `idDepartment`, dan `idEmployee`.
   - Belum ada model `DepartmentModel`, `EmployeeModel`, service read-only `HrDirectoryService`, maupun layar `HrAttendanceMonitoringScreen`.
   - Menu **Monitoring Presensi Harian** pada tab Verifikasi di `HrShell` masih berupa placeholder bertanda `Tahap 6D`.
   - Selain itu, pengujian viewport ponsel (`430x920`) menemukan dan memperbaiki overflow horizontal (`106px`) pada header badge/jam `HrShell`.

---

## 2. Endpoint & Parameter Filter yang Digunakan

| Endpoint | Method | Role | Parameter Query yang Digunakan |
|---|---|---|---|
| `/api/attendances` | `GET` | `hr` (monitoring operasional) | `tanggal_mulai`, `tanggal_selesai`, `status_kehadiran`, `id_department`, `id_employee`, `page`, `per_page` |
| `/api/attendances/{id}` | `GET` | `hr` | Path `id` |
| `/api/departments` | `GET` | `admin,hr` | `status_departemen=Aktif`, `per_page=100` |
| `/api/employees` | `GET` | `admin,hr` | `id_department`, `status_karyawan`, `search`, `per_page=100` |

---

## 3. Contoh Response API Aktual yang Diverifikasi (Referensi Controller + MockClient Test)

### `GET /api/attendances`
```json
{
  "message": "Daftar presensi berhasil diambil.",
  "data": {
    "current_page": 1,
    "last_page": 2,
    "per_page": 15,
    "total": 18,
    "data": [
      {
        "id_attendance": 501,
        "id_employee": 12,
        "id_location": 1,
        "tanggal_presensi": "2026-06-15",
        "waktu_masuk": "2026-06-15T08:02:00+07:00",
        "latitude_masuk": -6.5544,
        "longitude_masuk": 107.4185,
        "jarak_masuk_meter": 12.4,
        "waktu_pulang": "2026-06-15T17:10:00+07:00",
        "latitude_pulang": -6.5545,
        "longitude_pulang": 107.4186,
        "durasi_jam_kerja": 9.13,
        "status_kehadiran": "Hadir",
        "keterangan": "Presensi tercatat normal",
        "employee": {
          "id_employee": 12,
          "employee_code": "PRJ-012",
          "nama_karyawan": "Budi Santoso",
          "status_karyawan": "Aktif",
          "department": { "id_department": 1, "nama_departemen": "Produksi" },
          "position": { "id_position": 2, "nama_jabatan": "Operator Senior" }
        },
        "location": {
          "id_location": 1,
          "nama_lokasi": "Kantor Pusat PRJ",
          "latitude": -6.5544,
          "longitude": 107.4185,
          "radius_meter": 100,
          "status_lokasi": "Aktif"
        },
        "overtime_record": {
          "status_overtime": "Disetujui",
          "durasi_potensi_menit": 90,
          "durasi_disetujui_menit": 60,
          "catatan_admin": "Lembur akhir shift disetujui"
        }
      }
    ]
  }
}
```

---

## 4. Fitur yang Diimplementasikan

1. **Dashboard Ringkasan Monitoring Presensi (`HrAttendanceMonitoringScreen`)**
   - Menampilkan **Total Tercatat** dari `meta.total` server.
   - Menampilkan rincian jumlah **Hadir, Terlambat, Izin, Sakit, Alpha** yang dihitung valid dari data respons aktual dengan keterangan transparan apakah mencakup seluruh hasil atau halaman aktif.
   - Tidak membuat angka dummy: menampilkan keterangan eksplisit bahwa data karyawan *"Belum Presensi"* tidak disediakan langsung oleh endpoint `GET /api/attendances`.

2. **Filter, Pencarian Karyawan, & Pagination**
   - Date picker **Tanggal Mulai (`Dari`)** dan **Tanggal Selesai (`Sampai`)** + tombol cepat **Hari Ini** dan **Bulan Ini**.
   - Dropdown **Departemen** (dari `GET /api/departments`) yang otomatis menyaring dropdown **Karyawan** (dari `GET /api/employees`).
   - Dialog **Cari Karyawan** (ikon search di AppBar) yang memanggil `GET /api/employees?search=...` lalu memilih `id_employee` untuk memfilter presensi.
   - Filter chip **Status Kehadiran** (`Semua`, `Hadir`, `Terlambat`, `Izin`, `Sakit`, `Alpha`).
   - Setiap perubahan filter memanggil ulang API dengan `page=1`, dan tombol pagination (**Sebelumnya** / **Berikutnya** + `Hal. X / Y` + `Total N data`) mempertahankan seluruh filter aktif.

3. **Kartu Daftar & Modal Detail Presensi**
   - Tata letak kartu vertikal yang nyaman pada layar Android (tanpa tabel horizontal sempit): menampilkan nama karyawan, kode karyawan, departemen, jabatan, tanggal, status kehadiran, jam masuk, jam pulang, durasi kerja, lokasi, dan badge lembur (jika ada).
   - Mengetuk kartu membuka **Detail Presensi Karyawan** (`GET /api/attendances/{id}`) yang menampilkan identitas karyawan, waktu masuk/pulang, durasi, lokasi, jarak dari kantor, koordinat masuk & pulang, keterangan, dan detail lembur (`status`, durasi potensi/disetujui, catatan).

4. **RBAC & Integrasi `HrShell`**
   - Guard eksplisit `if (!widget.user.isHr)` menampilkan halaman **Akses Khusus Role HR** untuk role selain HR (`admin`/`karyawan`).
   - Tidak ada tombol persetujuan izin/lembur, hitung ulang, atau klasifikasi di layar monitoring ini.
   - Menu **Monitoring Presensi Harian** pada tab **Verifikasi** di `HrShell` aktif penuh menggunakan `AttendanceService` & `HrDirectoryService` berbasis `ApiClient` terpusat.

---

## 5. Daftar File Baru dan Diubah

### File Baru
1. `lib/models/department_model.dart` — `DepartmentModel`.
2. `lib/models/employee_model.dart` — `EmployeeModel`.
3. `lib/services/hr_directory_service.dart` — `HrDirectoryService` (`GET /api/departments`, `GET /api/employees`) & `DirectoryListResult<T>`.
4. `lib/screens/hr/hr_attendance_monitoring_screen.dart` — Layar Monitoring Presensi Harian HR, dialog pencarian karyawan, dan detail sheet presensi.
5. `test/tahap_6d1_test.dart` — Suite pengujian otomatis mencakup 12 aspek pengujian Bagian 10.
6. `TAHAP_6D1_MONITORING_PRESENSI_HR.md` — Laporan ini.

### File Diubah
1. `lib/models/attendance_model.dart` — Penambahan parsing relasi `employee` (`EmployeeModel`) serta detail `overtime_record` (`overtimePotensiMenit`, `overtimeDisetujuiMenit`, `overtimeCatatan`, `hasOvertime`).
2. `lib/services/attendance_service.dart` — Penambahan parameter opsional `tanggalMulai`, `tanggalSelesai`, `idDepartment`, dan `idEmployee` pada `fetchAttendanceHistory()`.
3. `lib/screens/hr/hr_screens.dart` — Export `hr_attendance_monitoring_screen.dart`.
4. `lib/screens/shells/hr_shell.dart` — Aktivasi menu **Monitoring Presensi Harian** pada tab Verifikasi, injeksi `HrDirectoryService`, dan perbaikan responsif header `Wrap` (menghilangkan overflow `106px` pada layar sempit Android).
5. `lib/main.dart` — Injeksi `HrDirectoryService(apiClient: _controller.apiClient)` pada `AuthGate` untuk `HrShell`.

---

## 6. Hasil Pengujian & Verifikasi Teknis

| Pemeriksaan | Perintah | Hasil |
|---|---|---|
| Formatting | `dart format` | **PASS** — seluruh file baru & diubah terformat rapi |
| Static Analysis | `flutter analyze` | **PASS** — `No issues found! (ran in 5.3s)` |
| Unit & Widget Tests | `flutter test` | **PASS** — **`68/68` tests passed** (62 test lama Tahap 6B & 6C + 6 test suite Tahap 6D.1 mencakup seluruh 12 poin pengujian Bagian 10) |

### Cakupan 12 Poin Pengujian di `test/tahap_6d1_test.dart`
1. Parsing data monitoring (`AttendanceModel`, `DepartmentModel`, `EmployeeModel`, relasi `overtime_record`).
2. Request API & query parameter lengkap (`tanggal_mulai`, `tanggal_selesai`, `status_kehadiran`, `id_department`, `id_employee`, `page`).
3. Filter tanggal (preset `Bulan Ini` memperbarui rentang tanggal & reset `page=1`).
4. Filter status (`Terlambat` mengirim `status_kehadiran=Terlambat` & reset `page=1`).
5. Filter departemen & karyawan + pencarian nama/kode (`GET /api/departments` & `GET /api/employees?search=...`).
6. Pagination (`Hal. 1 / 2` -> `Hal. 2 / 2` sambil mempertahankan filter `status_kehadiran=Terlambat`).
7. Detail presensi bottom sheet (`GET /api/attendances/{id}` menampilkan jarak, keterangan, & catatan lembur).
8. Loading state (`Memuat data monitoring presensi...`).
9. Empty state (`Tidak Ada Data Presensi` + tombol `Reset Filter`).
10. Error state & retry (`Gagal Memuat Monitoring Presensi` + `Coba Lagi`).
11. RBAC HR (role `karyawan` & `admin` ditolak pada `HrAttendanceMonitoringScreen`).
12. Navigasi `HrShell` tab Verifikasi -> `Monitoring Presensi Harian` pada viewport ponsel `430x920` tanpa overflow.

### Catatan Kejujuran Pengujian
- Seluruh pengujian pada sesi ini menggunakan `MockClient` pada Flutter test suite. **Pengujian E2E langsung terhadap server Laravel aktual (`http://192.168.1.157:8000/api`) dan perangkat Android fisik belum dijalankan dalam sesi ini** dan tetap perlu diverifikasi saat QA perangkat nyata.

---

## 7. Masalah yang Belum Selesai & Tahap Selanjutnya

1. **Verifikasi E2E dengan Backend Laravel Aktif:** Perlu uji langsung pada HP Android menggunakan akun HR untuk memverifikasi volume data departemen/karyawan dan performa pagination nyata.
2. **Statistik "Belum Presensi" Global:** Karena `GET /api/attendances` hanya mengembalikan rekaman presensi yang tercatat, metrik "Belum Presensi" tidak dikarang di frontend (jika suatu saat dibutuhkan di laporan agregat, dapat memanfaatkan endpoint `GET /api/reports/attendances` pada Tahap Laporan HR).
3. **Sub-Tahap 6D Berikutnya:**
   - **Tahap 6D.2:** Verifikasi Izin & Sakit HR (`GET /leave-requests`, `POST /leave-requests/{id}/approve|reject`).
   - **Tahap 6D.3:** Persetujuan Lembur HR (`GET /overtimes`, `POST /overtimes/{id}/approve|reject`).
   - **Tahap 6D.4:** Laporan Presensi & Klasifikasi HR + Ekspor CSV/PDF.
