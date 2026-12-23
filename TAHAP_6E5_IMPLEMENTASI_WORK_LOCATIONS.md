# LAPORAN IMPLEMENTASI TAHAP 6E.5 — CRUD WORK LOCATIONS

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Scope**: Frontend Flutter Only — Pengelolaan Lokasi Kerja & Radius Geofence GPS (`AdminWorkLocationsScreen`, `WorkLocationFormScreen`, `AdminWorkLocationService`), Helper GPS Opsional via `LocationService`, & Integrasi `AdminShell`  
**Backend & Database**: **READ-ONLY** (tidak ada perubahan pada controller, route, model, migration, seeder Laravel, database MySQL, maupun mekanisme presensi GPS karyawan Tahap 6C.1).

---

## 1. File Baru & File yang Diubah

### File Baru
- `lib/services/admin/admin_work_location_service.dart` — `AdminWorkLocationService` modular untuk operasi CRUD & status `/api/work-locations` via `ApiClient` terpusat + helper `isRelationDeleteConstraint()`.
- `lib/screens/admin/work_location_form_screen.dart` — `WorkLocationFormScreen` (form tambah/edit lokasi kerja, validasi koordinat & radius geofence, tombol opsional **Ambil Lokasi Perangkat Saya** memakai `LocationService` yang sudah tersedia, error inline HTTP `422`).
- `lib/screens/admin/admin_work_locations_screen.dart` — `AdminWorkLocationsScreen` (memuat seluruh lokasi via `?include_inactive=1`, pencarian & filter status di sisi klien tanpa pagination palsu, detail bottom sheet, toggle status, & hapus/nonaktif).
- `test/tahap_6e5_test.dart` — Unit & widget test komprehensif Tahap 6E.5.
- `TAHAP_6E5_IMPLEMENTASI_WORK_LOCATIONS.md` — Laporan implementasi Tahap 6E.5 ini.

### File Diubah
- `lib/models/work_location_model.dart` — Menggunakan kembali seluruh field eksisting secara backward-compatible dan menambahkan `WorkLocationValidator`, getter `isActive`, serta `formattedCoordinates`.
- `lib/screens/admin/admin_screens.dart` — Mengekspor `admin_work_locations_screen.dart` dan `work_location_form_screen.dart`.
- `lib/screens/shells/admin_shell.dart` — Injeksi opsional `AdminWorkLocationService` & `LocationService`, mengaktifkan menu **Lokasi Kerja** pada Tab **Master** (menghapus badge `Tahap 6E`), serta menyegarkan kartu lokasi geofence aktif di Beranda Admin setelah kembali dari layar pengelolaan lokasi.
- `lib/main.dart` — Menyediakan `sharedAdminWorkLocationService` dan meneruskan `locationService` pada `AuthGate` ke `AdminShell`.

*(Helper `ApiConfig.workLocationsUrl` dan `ApiConfig.workLocationDetailUrl(int id)` sudah tersedia sejak Tahap 6B sehingga tidak perlu diubah.)*

---

## 2. Endpoint yang Digunakan

| Operasi | Method & Endpoint | Parameter / Payload |
| :--- | :--- | :--- |
| Daftar Lokasi (Aktif & Nonaktif) | `GET /api/work-locations` | Query **hanya** `include_inactive=1` (non-paginated, **tanpa** `page`, `per_page`, `search`, atau `status_lokasi`) |
| Detail Lokasi | `GET /api/work-locations/{id}` | Mengembalikan detail 1 lokasi (aktif maupun nonaktif untuk Admin/HR) |
| Tambah Lokasi | `POST /api/work-locations` | `{ nama_lokasi, alamat?, latitude, longitude, radius_meter, status_lokasi }` |
| Edit / Ubah Status Lokasi | `PUT /api/work-locations/{id}` | `{ nama_lokasi?, alamat?, latitude?, longitude?, radius_meter?, status_lokasi? }` |
| Hapus Lokasi | `DELETE /api/work-locations/{id}` | Hapus lokasi; HTTP `422` bila masih dipakai presensi -> tawarkan Nonaktifkan |

---

## 3. Implementasi CRUD & Validasi Geofence

- **Daftar & Filter/Pencarian Sisi Klien**:
  - `AdminWorkLocationsScreen` memuat seluruh lokasi dengan `?include_inactive=1` dan **tidak** menampilkan pagination palsu.
  - Pencarian (`nama_lokasi` & `alamat`) serta filter status (`Semua`, `Aktif`, `Tidak Aktif`) diproses langsung di sisi klien tanpa mengirim query yang tidak didukung backend.
  - Setiap kartu menampilkan nama lokasi, alamat, koordinat (`latitude, longitude` 6 desimal), radius (`Radius X m`), `AdminStatusBadge`, serta tombol `Edit`, `Nonaktifkan`/`Aktifkan`, dan `Hapus`.
- **Validasi Geofence (`WorkLocationValidator`)**:
  - `nama_lokasi`: wajib diisi, maksimal `100` karakter.
  - `latitude`: wajib angka desimal valid, `-90` s.d. `90` (keyboard numerik bertanda & desimal).
  - `longitude`: wajib angka desimal valid, `-180` s.d. `180` (keyboard numerik bertanda & desimal).
  - `radius_meter`: wajib bilangan bulat `10` s.d. `10000` meter.
  - `status_lokasi`: `Aktif` atau `Tidak Aktif`.
- **Penanganan Hapus & HTTP 422**:
  - `AdminWorkLocationService.isRelationDeleteConstraint()` memeriksa pesan aktual backend (`presensi`, `digunakan`, `relasi`, `tidak aktif`, `nonaktif`) sebelum menampilkan `showAdminDeleteBlockedDialog` dengan opsi **"Nonaktifkan Lokasi Kerja"** (`PUT status_lokasi: "Tidak Aktif"`). Tidak menganggap semua HTTP `422` sebagai kendala relasi.

---

## 4. Implementasi GPS Helper (`Ambil Lokasi Perangkat Saya`)

- Menggunakan ulang `LocationService` (`getCurrentLocation()`, `openAppSettings()`, `openLocationSettings()`) tanpa menduplikasi permission handler maupun mengubah alur GPS presensi karyawan (Tahap 6C.1).
- Ketika Admin menekan **"Ambil Lokasi Perangkat Saya"**:
  1. Memeriksa layanan GPS aktif, izin lokasi (`denied`, `deniedForever`), anti-Fake GPS (`isMocked`), dan akurasi sinyal (`<= 100 m`).
  2. Jika gagal karena `permissionDeniedForever`, menampilkan tombol **"Buka Pengaturan Aplikasi"**; jika `serviceDisabled`, menampilkan **"Buka Pengaturan Lokasi"**.
  3. Jika berhasil, menampilkan dialog konfirmasi (**"Gunakan Koordinat Perangkat?"**) berisi Latitude, Longitude, dan Akurasi (`±X.X meter`). Koordinat **tidak** pernah langsung dikirim ke server tanpa konfirmasi Admin, dan tetap dapat diedit secara manual sebelum menekan Simpan.

---

## 5. Implementasi RBAC

- Baik `AdminWorkLocationsScreen` maupun `WorkLocationFormScreen` dibungkus `AdminGuardScaffold(user: widget.user, ...)`.
- Role selain `admin` (HR, Karyawan, maupun role tak dikenal) langsung diblokir dengan tampilan *"Akses Khusus Administrator"* tanpa tombol Tambah/Edit/Nonaktifkan/Hapus.
- Mekanisme pengambilan lokasi aktif karyawan pada `AttendanceService` & `DashboardScreen` tidak diubah sama sekali.

---

## 6. Hasil Pengujian

| Perintah | Hasil | Keterangan |
| :--- | :--- | :--- |
| `dart format --output=none --set-exit-if-changed lib test` | **PASS** | `Formatted 89 files (0 changed)` |
| `flutter analyze` | **PASS** | `No issues found! (ran in 4.5s)` |
| `flutter test` | **PASS** | **115 / 115 All tests passed!** (seluruh 108 test lama + 7 test baru Tahap 6E.5) |

### Cakupan Pengujian Tahap 6E.5 (`test/tahap_6e5_test.dart`)
- Parsing `WorkLocationModel` (`isActive`, `formattedCoordinates`).
- Validasi `WorkLocationValidator` (nama, latitude `-90..90`, longitude `-180..180`, radius bulat `10..10000`).
- `GET /api/work-locations` mengirim hanya `include_inactive=1` (tanpa query yang tidak didukung), `GET` detail, `POST` create, `PUT` update/status, dan `DELETE`.
- Penanganan HTTP `401`, `403`, `404`, `422` (`fieldErrors` serta `isRelationDeleteConstraint` true vs false), dan `500`.
- Admin-only guard menolak HR & Karyawan.
- Widget test `WorkLocationFormScreen`: GPS helper (`permissionDeniedForever` -> `openAppSettings()`, GPS sukses -> dialog konfirmasi -> terapkan tanpa auto-submit) + validasi radius.
- Widget test `AdminWorkLocationsScreen` & navigasi Tab **Master** pada `AdminShell`: filter status & pencarian alamat di sisi klien tanpa request network ulang, tanpa pagination palsu, serta hapus `422` -> dialog tawarkan `Nonaktifkan Lokasi Kerja`.

> **Penegasan Jenis Pengujian**: Seluruh 115 pengujian otomatis dijalankan menggunakan **`MockClient`** (`package:http/testing.dart`) dan fake `LocationService`. Pengujian **End-to-End (E2E)** langsung terhadap server Laravel (`http://192.168.1.157:8000/api`) dan sensor GPS perangkat Android fisik **belum dijalankan**.

---

## 7. Kendala & Keterbatasan

1. **Ketinggian Header Tab Master di `AdminShell` pada Viewport Uji `800x600`**: Deskripsi 2 baris sempat menggeser item ke-4 (`Akun Pengguna & Role`) ke tepi `NavigationBar`. Deskripsi diringkas menjadi 1 baris agar keempat item teratas langsung terlihat dan item ke-5 (`Lokasi Kerja`) mudah di-scroll.
2. **Tidak Ada Picker Peta Interaktif**: Pemilihan koordinat dilakukan melalui input numerik manual atau tombol **Ambil Lokasi Perangkat Saya** (tanpa menambahkan dependency peta/Google Maps API key berbayar).
3. **Tahap Berikutnya (Belum Dikerjakan Sesuai Scope)**:
   - Tahap 6E.6: CRUD Work Schedules & Employee Work Schedules.
   - Tahap 6E.7: CRUD Holidays & Employee Day-Offs.
   - Tahap 6E.8: Activity Logs (Read-Only) & Finalisasi `AdminShell`.
   - Tahap 6F: Pengujian E2E & Release APK.
