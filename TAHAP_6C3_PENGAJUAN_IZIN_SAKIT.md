# LAPORAN TAHAP 6C.3 — IMPLEMENTASI PENGAJUAN IZIN DAN SAKIT KARYAWAN

**Project:** Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Fokus:** Frontend Flutter (Project Laravel dan database MySQL tidak dibuka maupun diubah)  
**Status Teknis Frontend:** Selesai pada level implementasi & pengujian otomatis (`flutter analyze` 0 issues, `53/53` Flutter tests lulus dengan `MockClient`; uji E2E langsung ke server Laravel & perangkat Android fisik belum dijalankan dalam sesi ini).

---

## 1. Hasil Audit Sebelum Implementasi

Audit dilakukan terhadap codebase Flutter serta catatan kontrak API hasil Audit Tahap 6A (`TAHAP_6A_AUDIT_FRONTEND_FLUTTER.md` dan transkrip audit controller `LeaveRequestController`):

1. **Kondisi Awal Flutter**
   - `ApiConfig` sudah memiliki `leaveRequestsUrl` (`$baseUrl/leave-requests`), namun belum memiliki `leaveRequestDetailUrl(int id)`.
   - `ApiClient` (`lib/core/network/api_client.dart`) sudah mendukung `postMultipart(...)` (multipart/form-data dengan Bearer token Sanctum dan parsing error `401`, `403`, `422` beserta `fieldErrors`, `429`, `500+`, offline, dan timeout).
   - `pubspec.yaml` belum memiliki package file picker untuk Android.
   - Menu **Ajukan Izin / Sakit** pada tab Pengajuan di `KaryawanShell` masih berupa placeholder bertanda `Tahap 6C.3`.
   - Belum ada model `LeaveRequestModel`, validator file/tanggal, service `LeaveRequestService`, maupun layar riwayat & form pengajuan.

2. **Temuan Kontrak Backend Terverifikasi (dari Audit Tahap 6A)**
   - **Endpoint yang tersedia untuk Karyawan:**
     - `GET /api/leave-requests` (daftar pengajuan scoped otomatis ke `id_employee` karyawan login, mendukung pagination Laravel).
     - `GET /api/leave-requests/{id}` (detail 1 pengajuan milik karyawan login; mengembalikan `403` untuk pengajuan karyawan lain dan `404` jika tidak ditemukan).
     - `POST /api/leave-requests` (khusus `role:karyawan` dengan karyawan berstatus `Aktif`).
   - **Endpoint yang TIDAK tersedia / BUKAN kewenangan Karyawan:**
     - Tidak ada endpoint pembatalan/hapus pengajuan di backend (`DELETE /leave-requests/{id}` tidak ada).
     - `POST /api/leave-requests/{id}/approve` dan `POST /api/leave-requests/{id}/reject` merupakan kewenangan khusus **`role:hr`**, sehingga tidak dipanggil dan tidak ditampilkan di sisi Karyawan.

---

## 2. Endpoint yang Diverifikasi & Kontrak Request / Response

### A. `GET /api/leave-requests`
- **Query parameter yang didukung backend:**
  - `jenis_pengajuan`: `Izin` | `Sakit` (opsional)
  - `status_pengajuan`: `Menunggu` | `Disetujui` | `Ditolak` (opsional)
  - `tanggal_mulai`: `YYYY-MM-DD` (opsional)
  - `tanggal_selesai`: `YYYY-MM-DD` (opsional)
  - `page`, `per_page` (`1..100`, default `15`)
- **Contoh Response `200 OK`:**
```json
{
  "message": "Daftar pengajuan izin dan sakit berhasil diambil.",
  "data": {
    "current_page": 1,
    "last_page": 2,
    "per_page": 15,
    "total": 18,
    "data": [
      {
        "id_leave_request": 18,
        "id_employee": 12,
        "jenis_pengajuan": "Sakit",
        "tanggal_mulai": "2026-06-10",
        "tanggal_selesai": "2026-06-12",
        "alasan": "Demam dan istirahat sesuai surat dokter",
        "lampiran_path": "leave_attachments/surat_dokter_12.pdf",
        "status_pengajuan": "Disetujui",
        "catatan_hr": "Surat dokter valid, disetujui 3 hari",
        "verified_by": 2,
        "verified_at": "2026-06-10T10:30:00+07:00",
        "created_at": "2026-06-10T07:15:00+07:00",
        "employee": { "nama_karyawan": "Budi Santoso" },
        "verifier": { "id_user": 2, "username": "hr_sari", "role": "hr" }
      }
    ]
  }
}
```

### B. `GET /api/leave-requests/{id}`
- **Response `200 OK`:** `{ "message": "Detail pengajuan izin/sakit berhasil diambil.", "data": { ... } }`
- **Error:** `403` (bukan milik karyawan login), `404` (tidak ditemukan).

### C. `POST /api/leave-requests` (`multipart/form-data`)
- **Field Request (persis sesuai aturan `LeaveRequestController@store`):**
  - `jenis_pengajuan` (`required`, `Izin` | `Sakit`)
  - `tanggal_mulai` (`required`, `YYYY-MM-DD`)
  - `tanggal_selesai` (`required`, `YYYY-MM-DD`, `after_or_equal:tanggal_mulai`)
  - `alasan` (`required`, string, maksimal `1000` karakter)
  - `lampiran` (`nullable`, file multipart, ekstensi `pdf, jpg, jpeg, png`, maksimal `2048 KB` / `2 MB`)
- **Response `201 Created`:**
```json
{
  "message": "Pengajuan Sakit berhasil dikirim dan menunggu verifikasi HR.",
  "data": {
    "id_leave_request": 25,
    "id_employee": 12,
    "jenis_pengajuan": "Sakit",
    "tanggal_mulai": "2026-06-15",
    "tanggal_selesai": "2026-06-16",
    "alasan": "Demam tinggi sesuai surat dokter",
    "lampiran_path": "leave_attachments/surat_dokter.pdf",
    "status_pengajuan": "Menunggu"
  }
}
```
- **Error yang ditangani:** `401` (force logout), `403`, `422` (`message` + `errors` per field termasuk bentrok tanggal), `429`, `500+`, `SocketException` (offline), dan `TimeoutException`.

---

## 3. Fitur yang Diimplementasikan

1. **Form Pengajuan Izin & Sakit (`LeaveRequestFormScreen`)**
   - Pilihan jenis pengajuan: **Izin** atau **Sakit** (menampilkan info rekomendasi surat dokter saat memilih `Sakit`).
   - Pemilih **Tanggal Mulai** dan **Tanggal Selesai** dengan perhitungan otomatis durasi hari kalender serta validasi ketat `tanggal_selesai >= tanggal_mulai`.
   - Input **Alasan / Keterangan** (`maxLength: 1000`, wajib diisi).
   - **Upload Lampiran (`lampiran`)** menggunakan `file_picker: ^13.6.3` (`FilePicker.pickFile` kompatibel Android SAF tanpa izin storage legacy):
     - Validasi ekstensi (`pdf`, `jpg`, `jpeg`, `png`) dan batas ukuran (`<= 2 MB` / `2048 KB`) serta penolakan file kosong.
     - Menampilkan nama file, ekstensi, dan ukuran file (`KB`/`MB`).
     - Mendukung aksi **Ganti** dan **Hapus** lampiran sebelum pengiriman.
     - Indikator loading saat memilih file dan saat mengirim ke server.
     - Penampilan banner error jelas untuk validasi `422` (termasuk detail `fieldErrors`), `401`, `403`, `429`, `500+`, offline, dan timeout.
     - Tidak mencetak token, isi file, maupun data sensitif ke log.

2. **Riwayat & Detail Pengajuan Karyawan (`LeaveRequestsScreen`)**
   - Menampilkan daftar pengajuan khusus milik karyawan login (`GET /api/leave-requests`) dengan filter **Jenis** (`Semua`, `Izin`, `Sakit`), filter **Status** (`Semua`, `Menunggu`, `Disetujui`, `Ditolak`), dan **Pagination** (`Hal. X / Y`, `Sebelumnya`, `Berikutnya`).
   - Kartu menampilkan jenis pengajuan, rentang tanggal & jumlah hari, alasan, tanggal pengajuan, nama lampiran (bila ada), serta badge status konsisten (`Menunggu`, `Disetujui`, `Ditolak`).
   - Informasi khusus status:
     - **Disetujui:** menampilkan informasi bahwa pengajuan telah diverifikasi dan disetujui HR.
     - **Ditolak:** menampilkan **Catatan HR** apabila tersedia.
     - **Menunggu:** menandakan pengajuan sedang menunggu verifikasi HR.
   - **Kepatuhan RBAC:** tidak tersedia tombol persetujuan (`Setujui`) maupun penolakan (`Tolak`) pada sisi Karyawan.
   - Modal **Detail Pengajuan** (`GET /api/leave-requests/{id}`) menampilkan rincian lengkap, lampiran, nama verifikator HR, waktu verifikasi, dan catatan HR.
   - Dilengkapi loading state, error state + tombol `Coba Lagi`, empty state + tombol `Ajukan Sekarang`, pull-to-refresh, dan auto-refresh setelah submit sukses.

3. **Integrasi Navigasi (`KaryawanShell` & `AuthGate`)**
   - Menu **Ajukan Izin / Sakit** pada tab **Pengajuan** di `KaryawanShell` kini aktif penuh dan menavigasi ke `LeaveRequestsScreen` (dan FAB `Ajukan Baru` ke `LeaveRequestFormScreen`).
   - Seluruh fitur sebelumnya tetap utuh tanpa regresi (Presensi GPS 6C.1, Riwayat Presensi Harian, Jadwal Kerja & Hari Libur, Lembur Pribadi 6C.2, Rekap Bulanan, dan Klasifikasi).

---

## 4. Implementasi Multipart Upload

Pengiriman file dilakukan melalui `ApiClient.postMultipart()` (`lib/core/network/api_client.dart`) dari `LeaveRequestService.submitLeaveRequest()`:
- Header otomatis: `Accept: application/json` dan `Authorization: Bearer <token>` dari `TokenStorageService`.
- Field teks: `jenis_pengajuan`, `tanggal_mulai`, `tanggal_selesai`, `alasan`.
- Field file (hanya ditambahkan bila pengguna melampirkan file yang lolos `LeaveRequestValidator.validateAttachment`):
  ```dart
  http.MultipartFile.fromBytes(
    'lampiran',
    attachment.bytes,
    filename: attachment.fileName,
  )
  ```
- Timeout pengiriman multipart diatur `25 detik` agar memadai untuk unggahan lampiran hingga `2 MB`.

---

## 5. Daftar File Baru dan Diubah

### File Baru
1. `lib/models/leave_request_model.dart` — `PickedAttachment`, `LeaveRequestValidator`, `LeaveRequestModel`.
2. `lib/services/leave_request_service.dart` — `LeaveRequestService`, `LeaveRequestListResult`, `LeaveRequestDetailResult`.
3. `lib/screens/karyawan/leave_request_form_screen.dart` — Layar form pengajuan Izin/Sakit + pemilihan/validasi lampiran.
4. `lib/screens/karyawan/leave_requests_screen.dart` — Layar riwayat pengajuan, filter, pagination, dan detail bottom sheet.
5. `test/tahap_6c3_test.dart` — Suite pengujian otomatis mencakup seluruh 12 aspek pengujian Tahap 6C.3.
6. `TAHAP_6C3_PENGAJUAN_IZIN_SAKIT.md` — Laporan ini.

### File Diubah
1. `pubspec.yaml` & `pubspec.lock` — Penambahan dependency `file_picker: ^13.6.3`.
2. `lib/core/config/api_config.dart` — Penambahan `leaveRequestDetailUrl(int id)`.
3. `lib/screens/karyawan/karyawan_screens.dart` — Export `leave_request_form_screen.dart` & `leave_requests_screen.dart`.
4. `lib/screens/shells/karyawan_shell.dart` — Aktivasi menu **Ajukan Izin / Sakit** pada tab Pengajuan & injeksi `LeaveRequestService`.
5. `lib/main.dart` — Injeksi `LeaveRequestService(apiClient: _controller.apiClient)` pada `AuthGate` untuk `KaryawanShell`.

---

## 6. Hasil Pengujian & Verifikasi Teknis

| Pemeriksaan | Perintah | Hasil |
|---|---|---|
| Dependency | `flutter pub add file_picker` | Terpasang `file_picker ^13.6.3` (catatan: Windows symlink notice muncul untuk build desktop Windows, tidak memengaruhi Android/test) |
| Formatting | `dart format` | **PASS** — seluruh file baru & diubah terformat rapi |
| Static Analysis | `flutter analyze` | **PASS** — `No issues found! (ran in 5.9s)` |
| Unit & Widget Tests | `flutter test` | **PASS** — **`53/53` tests passed** (31 test Tahap 6B & 6C.1 + 12 test Tahap 6C.2 + 10 test Tahap 6C.3 mencakup 12 poin pengujian Bagian I) |

### Cakupan 12 Poin Pengujian di `test/tahap_6c3_test.dart`
1. Parsing `LeaveRequestModel` lengkap (`jenis_pengajuan`, `jumlahHari`, `lampiran_path`, `status_pengajuan`, `verifier`, `catatan_hr`).
2. `LeaveRequestService.fetchLeaveRequests` — query filter `jenis_pengajuan`, `status_pengajuan`, `page`, dan `PaginatedMeta`.
3. `LeaveRequestService.submitLeaveRequest` — `POST /api/leave-requests` mengembalikan `201 Created`.
4. Multipart upload — verifikasi `Content-Type: multipart/form-data`, `Authorization: Bearer ...`, field teks, dan part `name="lampiran"` + `filename="surat_dokter.pdf"`.
5. Validasi tanggal — menolak `tanggal_selesai < tanggal_mulai`, menerima tanggal sama maupun lebih besar.
6. Validasi file — menolak ekstensi `.docx`/`.exe`, ukuran `> 2 MB`, dan file kosong; menerima `.pdf`/`.jpg`/`.png` valid.
7. Penanganan HTTP `422` — mem-parsing `message` & `fieldErrors` dan menampilkannya pada banner error form.
8. Penanganan offline (`SocketException`) — terklasifikasi `ApiErrorType.networkOffline` dengan pesan ramah.
9. Tampilan riwayat `LeaveRequestsScreen` — daftar pengajuan, filter, badge, dan lampiran.
10. Detail pengajuan bottom sheet (`GET /api/leave-requests/{id}`) — menampilkan verifikator HR, catatan HR, dan lampiran.
11. Status pengajuan (`Menunggu`, `Disetujui`, `Ditolak`) & verifikasi RBAC (**tanpa** tombol `Setujui`/`Tolak`).
12. Integrasi navigasi `KaryawanShell` pada viewport Android `420x900` — tab Pengajuan membuka `LeaveRequestsScreen` dan FAB membuka `LeaveRequestFormScreen`.

### Catatan Bukti Screenshot & Batasan Pengujian
- Seluruh pengujian pada sesi ini dijalankan secara otomatis menggunakan `flutter test` + `MockClient` (tidak ada screenshot perangkat fisik).
- **Kejujuran status integrasi:** Integrasi langsung (*end-to-end*) terhadap server Laravel lokal (`http://192.168.1.157:8000/api`) dan penyimpanan file aktual pada perangkat Android fisik **belum dijalankan dalam sesi ini**, sehingga pengujian pada perangkat nyata masih wajib dilakukan saat verifikasi QA langsung.

---

## 7. Masalah yang Belum Selesai & Tahap Selanjutnya

1. **Verifikasi E2E Perangkat Android Fisik + Server Laravel Aktual:** Perlu uji langsung pengiriman form dengan file PDF & JPG asli dari storage Android ke `POST /api/leave-requests` untuk memverifikasi MIME detection Laravel, penyimpanan file di server, dan tampilan hasil pada `GET /api/leave-requests`.
2. **Pratinjau / Unduh Lampiran Terunggah:** Saat ini riwayat dan detail menampilkan nama file lampiran (`attachmentFileName`). Fitur membuka/mengunduh lampiran dari URL server dapat ditambahkan bila backend menyediakan endpoint/URL unduhan publik atau signed URL (dapat diselaraskan bersama modul ekspor/preview file pada Tahap 6D/6F).
3. **Windows Developer Mode (Opsional):** Jika suatu saat ingin membangun target desktop Windows (`flutter run -d windows`), aktifkan Developer Mode Windows agar symlink plugin `file_picker` berjalan; untuk target Android hal ini tidak menghalangi.
4. **Tahap Berikutnya (`Tahap 6C.4`):** Implementasi Profil Karyawan lengkap & Ubah Password (`PUT /api/profile/password`).
