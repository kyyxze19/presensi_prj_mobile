# TAHAP 6C.1 — LAPORAN IMPLEMENTASI GPS DAN KEAMANAN PRESENSI

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Sub-Tahap**: `6C.1 — GPS dan Keamanan Presensi`  
**Backend Acuan**: Laravel 12 — `presensi-prj-api` (80 API routes)

---

## 1. Fitur yang Selesai

1. **Deteksi Mock Location (Anti Fake GPS)**:
   - `LocationService.validatePosition()` memeriksa `position.isMocked` pada koordinat live maupun fallback.
   - Jika `isMocked == true`, presensi ditolak sebelum mengirim request ke server dengan `GpsFailureType.mockLocationDetected` dan dialog **Fake GPS Terdeteksi**.
2. **Validasi Akurasi Koordinat GPS**:
   - Menolak koordinat dengan akurasi tidak valid (`<= 0`, non-finite) atau melebihi batas wajar (`maxAcceptableAccuracyMeters = 100.0` meter, dapat dikonfigurasi).
   - Menampilkan nilai akurasi aktual (`±xx.x meter`) pada pesan penolakan maupun ringkasan status GPS di Dashboard.
3. **Validasi Usia Koordinat pada Fallback Lokasi Terakhir (`getLastKnownPosition`)**:
   - Ketika `getCurrentPosition()` mengalami timeout (15 detik) dan jatuh ke `getLastKnownPosition()`, koordinat fallback **tetap melewati seluruh pemeriksaan keamanan** (`isMocked`, usia timestamp `<= 2 menit`, dan akurasi `<= 100 m`).
   - Koordinat lama (`> 2 menit`) ditolak dengan `GpsFailureType.staleLocation`.
4. **Penanganan Izin `denied`, `deniedForever`, & `serviceDisabled` + Integrasi `openAppSettings()`**:
   - `GpsResult` kini membawa `GpsFailureType` eksplisit (`serviceDisabled`, `permissionDenied`, `permissionDeniedForever`, `mockLocationDetected`, `lowAccuracy`, `staleLocation`, `timeout`, `unknown`).
   - Pada `permissionDeniedForever`, dialog menampilkan tombol **"Buka Pengaturan Aplikasi"** yang memanggil `LocationService.openAppSettings()`.
   - Pada `serviceDisabled`, dialog menampilkan tombol **"Buka Pengaturan GPS"** yang memanggil `LocationService.openLocationSettings()`.
   - Pada `mockLocationDetected`, `lowAccuracy`, `staleLocation`, `timeout`, dan `permissionDenied`, dialog menampilkan ikon & arahan tindakan yang tepat tanpa tombol redirect pengaturan yang keliru.
5. **Pemilihan Multi-Lokasi Kantor Aktif**:
   - `AttendanceService.fetchActiveWorkLocations()` & `fetchActiveWorkLocationsResult()` memfilter hanya lokasi berstatus `Aktif` dari `GET /api/work-locations` dan menyimpan daftarnya pada `activeWorkLocations`.
   - Jika terdapat **lebih dari 1 lokasi aktif**, kartu **Informasi Lokasi (LBS)** di `DashboardScreen` otomatis menampilkan dropdown **Pilih Lokasi Kantor Aktif**; `id_location` yang dipilih digunakan konsisten untuk `POST /api/locations/validate` maupun `POST /api/attendances/check-in` dan `check-out`.
   - Jika hanya ada 1 lokasi aktif, lokasi dipilih otomatis tanpa langkah tambahan.
6. **Validasi Geofence, Check-In, & Check-Out + Guard Role Eksplisit**:
   - Guard role di `_handlePresensiMasuk()` dan `_handlePresensiPulang()` diperketat menggunakan `widget.user.isKaryawan && widget.user.idEmployee != null` (selaras dengan middleware `role:karyawan` di backend).
   - Seluruh alur check-in, check-out, perhitungan durasi, dan status hari ini dipertahankan 100% kompatibel dengan kontrak Laravel.

---

## 2. File yang Dibuat / Diubah

| File | Jenis | Ringkasan Perubahan |
|---|---|---|
| `lib/services/location_service.dart` | Diubah | Menambahkan `GpsFailureType`, metadata `GpsResult`, `validatePosition()` (mock, usia fallback, akurasi), serta klasifikasi error `serviceDisabled` / `denied` / `deniedForever` / `timeout`. |
| `lib/services/attendance_service.dart` | Diubah | Menambahkan `fetchActiveWorkLocationsResult()`, `fetchActiveWorkLocations()`, filter `status_lokasi == 'Aktif'`, dan cache `activeWorkLocations` (kompatibel penuh dengan `fetchActiveWorkLocation()`). |
| `lib/screens/dashboard_screen.dart` | Diubah | Menambahkan dukungan multi-lokasi (`_workLocations` + dropdown pemilih lokasi aktif), memperbarui `_showGpsErrorDialog(GpsResult)` dengan integrasi `openAppSettings()` & `openLocationSettings()`, menampilkan akurasi GPS, dan memperketat cek `widget.user.isKaryawan`. |
| `test/widget_test.dart` | Diubah | Menambahkan 4 unit & widget test baru untuk seluruh skenario Tahap 6C.1 (total **31 test**). |
| `TAHAP_6C1_GPS_DAN_KEAMANAN_PRESENSI.md` | Baru | Laporan hasil implementasi & verifikasi Tahap 6C.1. |

---

## 3. Endpoint Backend yang Digunakan & Diverifikasi

- `GET /api/work-locations` — mengambil daftar lokasi kerja aktif (`status_lokasi: "Aktif"`).
- `POST /api/locations/validate` — validasi radius geofence Haversine (`id_location`, `latitude`, `longitude`).
- `POST /api/attendances/check-in` — mencatat presensi masuk karyawan (`201 Created`).
- `POST /api/attendances/check-out` — mencatat presensi pulang & durasi kerja (`200 OK`).
- `GET /api/attendances/today` — status presensi hari ini (`has_attendance`, `data`).

Verifikasi *read-only* terhadap backend Laravel aktual (`presensi-prj-api` + `presensi_prj`):
- Lokasi aktif tersedia: `id_location = 1` (`Kampus - Lokasi Uji`, radius `100m`).
- Validasi dalam radius: `jarak_meter: 0, dalam_radius: true`.
- Validasi luar radius: `jarak_meter: 1111.95, dalam_radius: false`.

---

## 4. Hasil `dart format`, `flutter analyze`, dan `flutter test`

- **`dart format`**: 4 file terformat bersih (0 perubahan tersisa pada pengecekan ulang).
- **`flutter analyze`**: `No issues found! (ran in 6.7s)`.
- **`flutter test`**: **31/31 tests passed (`All tests passed!`)**:
  - 27 test existing (Tahap 1–6B) seluruhnya lulus tanpa regresi.
  - 4 test baru Tahap 6C.1 seluruhnya lulus:
    1. `LocationService` menolak Fake GPS (`isMocked`), akurasi rendah (`> 100m`), & fallback stale (`> 2 menit`), serta menerima fallback segar (`30 detik`) dan GPS live akurat.
    2. `AttendanceService.fetchActiveWorkLocations()` memfilter hanya lokasi `Aktif` dan mengabaikan `Tidak Aktif`.
    3. `DashboardScreen` menampilkan dialog `Izin Lokasi Ditolak Permanen` & memanggil `openAppSettings()` pada `permissionDeniedForever`, serta menampilkan dialog `Fake GPS Terdeteksi` tanpa tombol settings pada `mockLocationDetected`.
    4. `DashboardScreen` menampilkan dropdown pemilih multi-lokasi saat >1 lokasi aktif dan mengirim `id_location` terpilih (`id_location: 2`) ke `validateLocation` & `submitCheckIn`.

---

## 5. Masalah yang Belum Selesai (Cakupan Sub-Tahap Berikutnya)

- Pengujian GPS langsung pada perangkat Android fisik (termasuk uji sinyal indoor/outdoor dan uji aplikasi Mock Location nyata) akan dilakukan bersama perangkat fisik pada **Tahap 6F**.
- Integrasi jadwal kerja dinamis (`GET /api/my-schedule`), riwayat presensi harian (`GET /api/attendances`), hari libur (`GET /api/holidays`), dan lembur (`GET /api/overtimes`) akan dikerjakan pada **Tahap 6C.2**.

---

## 6. Risiko & Rekomendasi

- **Risiko Indoor GPS Accuracy**: Pada area dalam gedung bertingkat, akurasi GPS kadang berada di kisaran `40–90m`. Batas `100.0m` dipilih agar seimbang antara keamanan dan kegunaan di lapangan; apabila pada uji lapangan HP fisik PT Prima Rama Jaya terlalu ketat/longgar, nilai `LocationService.defaultMaxAccuracyMeters` mudah disesuaikan dari satu konstanta.
- **Rekomendasi Langkah Berikutnya**: Siap melangkah ke **Tahap 6C.2 — Riwayat Presensi Harian, Jadwal Kerja Pribadi, Hari Libur, & Lembur Pribadi**.
