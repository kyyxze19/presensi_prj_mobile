# LAPORAN TAHAP 6C.2 — IMPLEMENTASI RIWAYAT PRESENSI, JADWAL KERJA, HARI LIBUR, DAN LEMBUR KARYAWAN

**Project:** Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Fokus:** Frontend Flutter (Backend Laravel & Database MySQL tidak dibuka/diubah sesuai aturan wajib Tahap 6C.2)  
**Status:** Selesai & Terverifikasi (`flutter analyze` 0 issues, `43/43` Flutter tests lulus)

---

## 1. Hasil Audit Sebelum Implementasi

Audit pada codebase Flutter aktual sebelum implementasi Tahap 6C.2 menghasilkan temuan berikut:

1. **Core & Infrastruktur API**
   - `ApiConfig` (`lib/core/config/api_config.dart`) sudah mendaftarkan `attendancesUrl`, `attendanceDetailUrl(id)`, `myScheduleUrl`, `holidaysUrl`, dan `overtimesUrl`, namun belum memiliki helper `overtimeDetailUrl(id)` dan `holidayDetailUrl(id)`.
   - `ApiClient` (`lib/core/network/api_client.dart`) sudah menyediakan parsing terpusat (`extractList()`, `extractPaginationMeta()`), injeksi Bearer token Sanctum, dan penanganan HTTP `401` (force logout), `403`, `422`, `429`, `500+`, timeout, dan offline.
   - `AppTheme` (`lib/core/theme/app_theme.dart`) dan `AppFormatters` (`lib/core/utils/formatters.dart`) sudah tersedia dan dapat diperluas untuk format tanggal ISO, jam `HH:mm WIB`, dan durasi menit.

2. **Model & Service Eksisting**
   - `AttendanceModel` (`lib/models/attendance_model.dart`) sudah digunakan untuk check-in/check-out/today, namun belum menampung field opsional `keterangan` dan status `overtime_record`.
   - `AttendanceService` (`lib/services/attendance_service.dart`) belum memiliki method untuk `GET /api/attendances` (riwayat + pagination + filter) dan `GET /api/attendances/{id}`.
   - Belum tersedia model maupun service untuk jadwal kerja pribadi (`/api/my-schedule`), hari libur (`/api/holidays`), dan lembur pribadi (`/api/overtimes`).

3. **Navigasi & UI `KaryawanShell` / `DashboardScreen`**
   - Pada `KaryawanShell`, menu **Riwayat Presensi Harian**, **Catatan Lembur Pribadi** (tab Riwayat), dan **Jadwal Kerja & Hari Libur Pribadi** (tab Pengajuan) masih berupa item placeholder berlabel `Tahap 6C`.
   - Pada `DashboardScreen`, masih terdapat teks jam operasional hardcoded (`'Jam Operasional Kerja: 08:00 - 17:00 WIB'`) yang perlu diganti agar membaca jadwal aktif dari `UserModel.formattedOperationalHours`.

---

## 2. Fitur yang Diimplementasikan

### A. Riwayat Presensi Harian (`AttendanceHistoryScreen`)
- Terintegrasi dengan `GET /api/attendances` dan `GET /api/attendances/{id}` melalui `AttendanceService` (`ApiClient`).
- Scope pribadi: hanya menampilkan data presensi milik karyawan yang sedang login (defensif memfilter `id_employee` jika tersedia).
- Filter **Bulan** (Semua Bulan / Januari–Desember) & **Tahun** (dikonversi otomatis ke query `tanggal_mulai` & `tanggal_selesai`), serta filter chip **Status Kehadiran** (`Semua`, `Hadir`, `Terlambat`, `Izin`, `Sakit`, `Alpha`).
- Dukungan **pagination** Laravel (`Hal. X / Y`, tombol `Sebelumnya` dan `Berikutnya`).
- Menampilkan tanggal terformat Indonesia, status badge, jam masuk, jam pulang, durasi kerja, dan lokasi kantor.
- Modal **Detail Presensi Harian** (`GET /api/attendances/{id}`) menampilkan koordinat masuk/pulang, jarak check-in meter, status lembur, dan keterangan; data otomatis ditarik ulang setelah menutup detail.
- Mendukung pull-to-refresh, loading state, error state + tombol `Coba Lagi`, dan empty state.

### B. Jadwal Kerja Pribadi & Kalender Hari Libur (`MyScheduleHolidaysScreen`)
- Terintegrasi dengan `GET /api/my-schedule` dan `GET /api/holidays` melalui `ScheduleHolidayService` (`ApiClient`).
- **Tanpa jam kerja atau daftar libur hardcoded:** seluruh jam masuk, jam pulang, toleransi, tipe jadwal (`Reguler`/`Shift`), hari kerja, hari libur mingguan (dihitung dinamis sebagai komplemen `hari_kerja`), status hari ini, OFF khusus, dan daftar hari libur berasal langsung dari backend Laravel.
- Menampilkan kartu **Jadwal Aktif & Status Hari Ini**, daftar **Jadwal Mingguan (Senin–Minggu)**, daftar **Jadwal OFF Khusus** (bila tersedia), serta **Kalender Bulanan Interaktif** dengan tombol ganti bulan (`<` / `>`) dan penanda visual Hari Libur, OFF Khusus, dan Hari Ini.
- Mengetuk tanggal hari libur pada kalender menampilkan ringkasan nama & keterangan hari libur; tersedia daftar hari libur bulanan beserta empty state yang jelas bila tidak ada hari libur pada bulan terpilih.
- `DashboardScreen` diperbarui agar tidak lagi menampilkan jam hardcoded `08:00 - 17:00 WIB`, melainkan memakai `user.formattedOperationalHours` bila tersedia.

### C. Lembur Pribadi — Read-Only (`OvertimeHistoryScreen`)
- Terintegrasi dengan `GET /api/overtimes` dan `GET /api/overtimes/{id}` melalui `OvertimeService` (`ApiClient`).
- Menampilkan ringkasan lembur (`Total Data`, `Potensi`, `Disetujui`), banner informasi read-only, filter status (`Semua`, `Menunggu`, `Disetujui`, `Ditolak`), daftar lembur (tanggal, rentang jam, durasi potensi & disetujui, status badge, catatan HR), dan modal **Detail Lembur Pribadi** (termasuk nama verifikator HR & catatan lengkap).
- **Kepatuhan RBAC:** tidak ada tombol persetujuan atau penolakan lembur pada sisi Karyawan (verifikasi & persetujuan merupakan kewenangan penuh HR).

### D. Integrasi Shell & Komponen Reusable
- Seluruh placeholder pada tab **Riwayat** di `KaryawanShell` kini aktif 100% (Riwayat Presensi Harian, Catatan Lembur Pribadi, Rekapitulasi Presensi Bulanan, dan Hasil Klasifikasi Kedisiplinan).
- Menu **Jadwal Kerja & Hari Libur Pribadi** pada tab **Pengajuan** di `KaryawanShell` kini aktif (hanya **Ajukan Izin / Sakit** yang tetap menunggu Tahap 6C.3).
- Seluruh service baru di-inject lewat `AuthGate` (`lib/main.dart`) menggunakan `_controller.apiClient` bersama agar intercept `401` force logout tetap bekerja seragam.

---

## 3. Daftar File yang Dibuat dan Diubah

### File Baru
1. `lib/models/work_schedule_model.dart` — `WorkScheduleModel`, `EmployeeDayOffModel`, `TodayScheduleStatus`, `MyScheduleModel`.
2. `lib/models/holiday_model.dart` — `HolidayModel`.
3. `lib/models/overtime_model.dart` — `OvertimeSummaryModel`, `OvertimeModel`.
4. `lib/services/schedule_holiday_service.dart` — `ScheduleHolidayService`, `MyScheduleResult`, `HolidayListResult`.
5. `lib/services/overtime_service.dart` — `OvertimeService`, `OvertimeListResult`, `OvertimeDetailResult`.
6. `lib/widgets/state_feedback_views.dart` — Komponen reusable `AppLoadingView`, `AppErrorView`, `AppEmptyView`, `AppStatusBadge`, `DetailInfoRow`.
7. `lib/screens/karyawan/attendance_history_screen.dart` — Layar Riwayat Presensi Harian & Detail Sheet.
8. `lib/screens/karyawan/my_schedule_holidays_screen.dart` — Layar Jadwal Kerja Pribadi & Kalender Hari Libur.
9. `lib/screens/karyawan/overtime_history_screen.dart` — Layar Lembur Pribadi (read-only) & Detail Sheet.
10. `test/tahap_6c2_test.dart` — 12 unit, service, dan widget test Tahap 6C.2.
11. `TAHAP_6C2_RIWAYAT_JADWAL_LIBUR_LEMBUR.md` — Laporan ini.

### File Diubah
1. `lib/core/config/api_config.dart` — Penambahan `overtimeDetailUrl(id)` dan `holidayDetailUrl(id)`.
2. `lib/core/utils/formatters.dart` — Penambahan `formatIndonesianDateFromIso`, `formatShortDateFromIso`, `formatDurationMinutes`, `formatTimeHm`, `toIsoDate`.
3. `lib/models/attendance_model.dart` — Penambahan field opsional `keterangan`, `overtimeStatus`, dan getter `formattedTanggal` (kompatibel penuh dengan kode/test lama).
4. `lib/services/attendance_service.dart` — Penambahan `AttendanceHistoryResult`, `fetchAttendanceHistory()`, dan `fetchAttendanceDetail()`.
5. `lib/screens/karyawan/karyawan_screens.dart` — Export 3 layar baru modul Karyawan.
6. `lib/screens/shells/karyawan_shell.dart` — Penghubungan navigasi aktif ke 3 layar baru & injeksi `ScheduleHolidayService` dan `OvertimeService`.
7. `lib/main.dart` — Injeksi `ScheduleHolidayService` dan `OvertimeService` ke `KaryawanShell` menggunakan `_controller.apiClient`.
8. `lib/screens/dashboard_screen.dart` — Mengganti teks jam kerja hardcoded `08:00 - 17:00 WIB` dengan `user.formattedOperationalHours`.

---

## 4. Endpoint API yang Digunakan

| Fitur | Method & Endpoint | Query / Parameter |
|---|---|---|
| Riwayat Presensi Harian | `GET /api/attendances` | `tanggal_mulai`, `tanggal_selesai`, `status_kehadiran`, `page`, `per_page` |
| Detail Presensi Harian | `GET /api/attendances/{id}` | Path `id` |
| Jadwal Kerja Pribadi | `GET /api/my-schedule` | Bearer Token Karyawan |
| Kalender & Daftar Hari Libur | `GET /api/holidays` | `bulan`, `tahun`, `page`, `per_page` |
| Daftar Lembur Pribadi | `GET /api/overtimes` | `status`, `tanggal_mulai`, `tanggal_selesai`, `page`, `per_page` |
| Detail Lembur Pribadi | `GET /api/overtimes/{id}` | Path `id` |

---

## 5. Contoh Struktur Response API yang Diverifikasi (Unit & MockClient Test)

### `GET /api/attendances` (Paginated Laravel)
```json
{
  "message": "Daftar presensi berhasil diambil.",
  "data": {
    "current_page": 1,
    "last_page": 2,
    "per_page": 15,
    "total": 16,
    "data": [
      {
        "id_attendance": 101,
        "id_employee": 12,
        "id_location": 1,
        "tanggal_presensi": "2026-05-12",
        "waktu_masuk": "2026-05-12T08:00:00+07:00",
        "waktu_pulang": "2026-05-12T17:00:00+07:00",
        "jarak_masuk_meter": 14.5,
        "durasi_jam_kerja": 9.0,
        "status_kehadiran": "Hadir",
        "keterangan": "Presensi valid di lokasi",
        "location": {
          "id_location": 1,
          "nama_lokasi": "Kantor Pusat PRJ",
          "latitude": -6.2,
          "longitude": 106.8,
          "radius_meter": 100,
          "status_lokasi": "Aktif"
        }
      }
    ]
  }
}
```

### `GET /api/my-schedule`
```json
{
  "message": "Jadwal berhasil dimuat.",
  "data": {
    "schedule": {
      "id_schedule": 3,
      "nama_jadwal": "Shift Pagi Operasional",
      "tipe_jadwal": "shift",
      "jam_masuk": "07:30:00",
      "jam_pulang": "16:30:00",
      "toleransi_menit": 15,
      "hari_kerja": ["Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"],
      "status_jadwal": "Aktif"
    },
    "assignment": {
      "berlaku_mulai": "2026-01-01",
      "berlaku_sampai": "2026-12-31"
    },
    "today": {
      "tanggal": "2026-05-12",
      "is_working_day": true,
      "reason": "Hari kerja sesuai jadwal shift pagi."
    },
    "day_offs": [
      {
        "id_day_off": 9,
        "tanggal": "2026-05-20",
        "alasan": "Tukar libur shift operasional"
      }
    ]
  }
}
```

### `GET /api/holidays`
```json
{
  "message": "Daftar hari libur.",
  "data": {
    "current_page": 1,
    "last_page": 1,
    "per_page": 31,
    "total": 1,
    "data": [
      {
        "id_holiday": 1,
        "tanggal": "2026-05-01",
        "nama_libur": "Hari Buruh Internasional",
        "jenis_libur": "Nasional",
        "berlaku_untuk": "semua",
        "status_libur": "Aktif",
        "keterangan": "Libur nasional"
      }
    ]
  }
}
```

### `GET /api/overtimes`
```json
{
  "message": "Daftar lembur pribadi.",
  "summary": {
    "total_records": 1,
    "total_potensi_menit": 105,
    "total_disetujui_menit": 90
  },
  "data": [
    {
      "id_overtime": 5,
      "id_attendance": 90,
      "waktu_mulai_potensi": "17:00:00",
      "waktu_selesai_potensi": "18:45:00",
      "durasi_potensi_menit": 105,
      "durasi_disetujui_menit": 90,
      "status_overtime": "Disetujui",
      "catatan_hr": "Sesuai surat tugas lembur",
      "approver": { "username": "hr_budi" },
      "attendance": { "tanggal_presensi": "2026-05-14" }
    }
  ]
}
```

---

## 6. Hasil Pengujian & Verifikasi Teknis

| Pemeriksaan | Perintah | Hasil |
|---|---|---|
| Formatting | `dart format` | **PASS** — seluruh file baru & diubah terformat rapi |
| Static Analysis | `flutter analyze` | **PASS** — `No issues found! (ran in 5.0s)` |
| Unit & Widget Tests | `flutter test` | **PASS** — **`43/43` tests passed** (31 test lama Tahap 6B & 6C.1 + 12 test baru Tahap 6C.2) |

### Ringkasan 12 Test Baru (`test/tahap_6c2_test.dart`)
1. Parsing `AttendanceModel` (`keterangan`, `overtime_record`, format tanggal & durasi).
2. Parsing `MyScheduleModel` (jadwal shift/reguler, libur mingguan dinamis, `today`, `day_offs`, format JSON string `hari_kerja`).
3. Parsing `HolidayModel` (`nama_libur`, `berlaku_untuk`, tanggal, keterangan).
4. Parsing `OvertimeModel` & `OvertimeSummaryModel` (`catatan_hr` / `catatan_admin`, durasi, approver, lokasi).
5. `AttendanceService.fetchAttendanceHistory` — verifikasi query `tanggal_mulai`, `tanggal_selesai`, `status_kehadiran`, `page`, dan `PaginatedMeta`.
6. `ScheduleHolidayService.fetchHolidays` & `fetchMySchedule` — verifikasi query `bulan`, `tahun`, serta error `networkOffline`.
7. `OvertimeService.fetchOvertimes` — verifikasi filter `status`, parsing `summary` & list item.
8. Widget test `AttendanceHistoryScreen` — loading state, data pribadi, detail bottom sheet, dan perpindahan halaman pagination (`Hal. 1 / 2` -> `Hal. 2 / 2`).
9. Widget test `AttendanceHistoryScreen` — error HTTP 500 + tombol `Coba Lagi` -> empty state.
10. Widget test `MyScheduleHolidaysScreen` — jadwal dinamis, daftar hari libur bulan Mei, perpindahan bulan ke Juni -> empty state hari libur.
11. Widget test `OvertimeHistoryScreen` — summary, catatan HR, detail bottom sheet, serta verifikasi RBAC (**tidak ada** tombol `Setujui`/`Tolak`).
12. Widget test `KaryawanShell` pada layar sempit Android (`420x900`) — navigasi aktif tab Riwayat & Pengajuan ke layar baru tanpa overflow maupun placeholder.

### Catatan Screenshot
Pengujian dilakukan secara otomatis melalui Flutter Widget Test (`flutter test`) dengan simulasi viewport ponsel Android `420x900` (berhasil mendeteksi dan memperbaiki overflow `6.8px` pada `DropdownButtonFormField` sebelum rilis). Screenshot perangkat fisik Android dapat diambil saat QA langsung terhadap server Laravel lokal.

---

## 7. Masalah yang Belum Selesai & Tahap Selanjutnya

1. **Pengajuan Izin & Sakit (`Tahap 6C.3`):** menu **Ajukan Izin / Sakit** (`POST /api/leave-requests` + multipart upload lampiran) pada tab Pengajuan masih bertanda `Tahap 6C.3` sesuai urutan master plan.
2. **Profil & Ubah Password (`Tahap 6C.4`):** integrasi `PUT /api/profile/password` dan pengayaan panel profil karyawan akan dikerjakan pada Tahap 6C.4.
3. **Verifikasi Perangkat Fisik (End-to-End):** direkomendasikan uji manual singkat pada HP Android fisik yang terhubung ke backend Laravel (`http://192.168.1.157:8000/api`) untuk memastikan kesesuaian payload nyata endpoint `GET /api/my-schedule` apabila terdapat variasi nama key tambahan di environment produksi.
