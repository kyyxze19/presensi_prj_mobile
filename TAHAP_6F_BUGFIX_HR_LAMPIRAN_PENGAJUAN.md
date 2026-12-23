# TAHAP 6F — INVESTIGASI & BUGFIX HR TIDAK BISA MELIHAT LAMPIRAN PENGAJUAN IZIN/SAKIT

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Backend Acuan (Read-Only)**: Laravel 12 API (`C:\NewLaragon\laragonFresh\www\presensi-prj-api`)  
**Tanggal Investigasi**: 23 Desember 2026  
**Status**: **BLOCKED BY MISSING BACKEND ENDPOINT (Menunggu Persetujuan Penambahan Endpoint Backend Terautentikasi)**

---

## 1. Ringkasan Temuan & Root Cause

Hasil audit menyeluruh pada source code Flutter dan backend Laravel (read-only) menemukan bahwa masalah ini berasal dari **dua lapis secara berurutan**, dengan **akar masalah utama berada di backend Laravel**:

### A. Root Cause Utama — Backend Laravel Belum Memiliki Endpoint Akses File Terautentikasi
1. **File lampiran disimpan pada disk privat `local` (`storage/app/private`)**:
   - Pada `C:\NewLaragon\laragonFresh\www\presensi-prj-api\app\Services\LeaveRequestService.php` (baris 61–64):
     ```php
     $lampiranPath = null;
     if ($lampiran !== null) {
         $lampiranPath = $lampiran->store('leave_attachments', 'local');
     }
     ```
   - Pada `config/filesystems.php` (baris 33–39), disk `local` mengarah ke `storage_path('app/private')`.
   - File unggahan karyawan benar-benar tersimpan secara fisik di server pada direktori privat:
     `C:\NewLaragon\laragonFresh\www\presensi-prj-api\storage\app\private\leave_attachments\KDfexzTRaN7qIZwEMjJUf9a3BNttMJQbdLqVOHd8.jpg` (`134.722 bytes`).
   - Direktori `public/storage` tidak ada (`False`), dan **tidak boleh** dibuat akses URL publik tanpa autentikasi karena dokumen lampiran (seperti surat keterangan dokter) bersifat sensitif/privat.

2. **Respons API hanya mengembalikan path relatif, bukan URL akses file**:
   - Model `App\Models\LeaveRequest` (`app/Models/LeaveRequest.php`) hanya menyerialisasi kolom database `lampiran_path` (contoh: `"leave_attachments/KDfexzTRaN7qIZwEMjJUf9a3BNttMJQbdLqVOHd8.jpg"`).
   - Field `lampiran_url` tidak pernah dikembalikan oleh `LeaveRequestController@index` maupun `LeaveRequestController@show`.

3. **Belum tersedia route/controller untuk membaca atau mengunduh file lampiran**:
   - Pada `routes/api.php` (baris 57–58, 80, 110–111), endpoint `leave-requests` yang tersedia saat ini **hanya**:
     - `GET /api/leave-requests`
     - `GET /api/leave-requests/{id}`
     - `POST /api/leave-requests`
     - `POST /api/leave-requests/{id}/approve`
     - `POST /api/leave-requests/{id}/reject`
   - Pada `routes/web.php` hanya terdapat `GET /`.
   - **Tidak ada** endpoint `GET /api/leave-requests/{id}/attachment` ataupun endpoint file-serving terautentikasi lainnya.

### B. Root Cause Sekunder — Frontend Flutter Belum Memiliki Aksi Lihat & Unduh Lampiran
1. `lib/screens/hr/hr_leave_verification_screen.dart` (baris 1166–1221) saat ini hanya merender `Container` statis (read-only) yang menampilkan `_item.attachmentFileName` dan `_item.lampiranPath` tanpa tombol **Lihat Lampiran** maupun **Unduh Lampiran**.
2. `lib/core/config/api_config.dart` dan `lib/services/leave_request_service.dart` belum memiliki helper URL dan method download bytes lampiran (meski `ApiClient.downloadBytes(...)` dengan Bearer token Sanctum sudah tersedia dan teruji pada `ReportService`).
3. `lib/models/leave_request_model.dart` sudah siap membaca `lampiran_path` dan `lampiran_url`, serta memiliki helper `hasAttachment` dan `attachmentFileName`.

---

## 2. Kepatuhan Batasan & Alasan Belum Mengubah Kode Aplikasi

Sesuai aturan wajib tugas ini:
- *"Jangan membuat URL publik yang membuka dokumen tanpa autentikasi."*
- *"Jangan mengubah backend Laravel secara langsung."*
- *"Jika ternyata backend belum menyediakan endpoint untuk melihat file, JANGAN membuat solusi palsu di frontend. Laporkan endpoint dan perubahan backend minimum yang dibutuhkan, lalu tunggu persetujuan."*

Oleh karena itu:
- **0 file source code Flutter maupun Laravel yang diubah** pada tahap investigasi ini.
- Tidak dibuat tombol palsu yang menembak endpoint `404` atau URL publik `/storage/...` tanpa autentikasi.

---

## 3. Perubahan Backend Minimum yang Dibutuhkan (Untuk Disetujui & Diterapkan di Project Laravel)

Tidak diperlukan perubahan database, migration, maupun struktur tabel sama sekali. Perubahan minimum hanya mencakup **2 file di project Laravel** (`routes/api.php` dan `app/Http/Controllers/Api/LeaveRequestController.php`):

### A. Penambahan 1 Route Terautentikasi (`routes/api.php`)
Di dalam grup middleware `Route::middleware(['auth:sanctum', 'active.user'])->group(...)` tepat di bawah `GET /leave-requests/{id}` (baris 58):

```php
Route::get('/leave-requests/{id}/attachment', [LeaveRequestController::class, 'attachment'])
    ->whereNumber('id');
```

### B. Penambahan Method `attachment()` (`app/Http/Controllers/Api/LeaveRequestController.php`)
Spesifikasi kontrak & keamanan:
- **HTTP Method & Path**: `GET /api/leave-requests/{id}/attachment`
- **Query Opsional**: `?download=1`
  - Tanpa `download=1` -> `Content-Disposition: inline; filename="..."` (untuk preview JPG/JPEG/PNG/PDF).
  - Dengan `download=1` -> `Content-Disposition: attachment; filename="..."` (untuk unduh file).
- **Autentikasi & RBAC Ketat**:
  - Tanpa Bearer token / token invalid -> otomatis ditolak `401 Unauthorized` oleh middleware `auth:sanctum`.
  - Akun nonaktif -> ditolak `401/403` oleh middleware `active.user`.
  - Role `karyawan`: hanya boleh mengakses lampiran pengajuan miliknya sendiri (`$user->id_employee && $leave->id_employee === $user->id_employee`); jika milik karyawan lain -> **`403 Forbidden`** (`{"message": "Anda tidak memiliki izin mengakses lampiran pengajuan ini."}`).
  - Role `hr` dan `admin`: diizinkan mengakses lampiran semua pengajuan (baik status `Menunggu`, `Disetujui`, maupun `Ditolak`, sehingga HR dapat memeriksa lampiran **sebelum** menyetujui/menolak).
- **Validasi Path & Error Handling**:
  - Pengajuan `{id}` tidak ditemukan -> **`404 Not Found`** (`{"message": "Pengajuan izin/sakit tidak ditemukan."}`).
  - `lampiran_path` null/kosong -> **`404 Not Found`** (`{"message": "Pengajuan ini tidak memiliki lampiran."}`).
  - Proteksi path traversal: pastikan path ternormalisasi berada di bawah prefix `leave_attachments/` dan tidak mengandung `..`.
  - File fisik tidak ditemukan pada `Storage::disk('local')->exists($path)` -> **`404 Not Found`** (`{"message": "File lampiran tidak ditemukan di server."}`).
- **Response Headers**:
  - `Content-Type`: MIME asli file (`image/jpeg`, `image/png`, `application/pdf`).
  - `Cache-Control: private, no-store`.
  - Mengembalikan stream/file langsung via `Storage::disk('local')->response(...)` atau `->download(...)`.

*(Opsional non-breaking)*: Pada `LeaveRequestController@index` dan `show`, kontrak JSON `lampiran_path` tetap dipertahankan; backend tidak wajib mengubah struktur JSON, atau boleh menambahkan accessor opsional `lampiran_url` yang menunjuk ke `/api/leave-requests/{id}/attachment` (tetap terproteksi Sanctum).

---

## 4. Rencana Implementasi Frontend Flutter (Segera Setelah Endpoint Backend Disetujui & Aktif)

Setelah endpoint `GET /api/leave-requests/{id}/attachment` tersedia di Laravel:

1. **`lib/core/config/api_config.dart`**:
   - Tambah `leaveRequestAttachmentUrl(int id, {bool download = false})`.
2. **`lib/services/leave_request_service.dart`**:
   - Tambah `fetchAttachment(int idLeaveRequest, {bool download = false})` memanfaatkan `ApiClient.downloadBytes(...)` (otomatis mengirim `Authorization: Bearer <sanctum_token>`, tanpa URL publik, dan menangani `401`, `403`, `404`, `429`, `500`, timeout, offline).
   - Validasi `Content-Type` respons (`image/jpeg`, `image/png`, `application/pdf`) dan ekstraksi nama file dari `Content-Disposition` / `attachmentFileName`.
3. **`lib/screens/hr/hr_leave_verification_screen.dart`** (dan opsi read-only milik sendiri pada `LeaveRequestsScreen`):
   - Pada blok **Lampiran Pendukung** di detail pengajuan (tersedia untuk status `Menunggu`, `Disetujui`, maupun `Ditolak` — sebelum maupun sesudah keputusan HR):
     - Tombol **Lihat Lampiran**:
       - Untuk `JPG / JPEG / PNG`: tampilkan modal/halaman preview gambar berbasis `Image.memory(bytes)` di dalam `InteractiveViewer` (mendukung pinch-to-zoom & pan) lengkap dengan loading indicator, pesan error yang jelas jika `404` / gagal muat, serta tombol **Unduh**.
       - Untuk `PDF`: simpan bytes ke file lokal sementara / unduh via `FilePicker.platform.saveFile` (atau buka via viewer PDF Android dengan dependensi ringan bila disetujui, mis. `open_filex` / `pdfx`), dengan pesan error yang jelas bila tidak ada aplikasi pembuka PDF atau file tidak ditemukan.
     - Tombol **Unduh Lampiran**:
       - Memanggil `GET /api/leave-requests/{id}/attachment?download=1` dengan Bearer token dan menyimpan file via `FilePicker.platform.saveFile` (mengikuti pola terverifikasi `ReportService.saveExportedFile`).
   - Setelah menutup preview/unduh lampiran, HR tetap berada pada detail pengajuan dan dapat langsung menekan **Setujui** atau **Tolak**.
4. **Automated Tests**:
   - Menambahkan unit & widget test pada `test/tahap_6d2_test.dart` untuk: request terautentikasi gambar JPG/PNG, PDF, HTTP `404` file tidak ditemukan, HTTP `401` tanpa token, HTTP `403` akses lintas karyawan, preview gambar, unduh file, dan alur HR menyetujui/menolak setelah melihat lampiran.

---

## 5. File yang Diubah

| Kategori | Jumlah File | Keterangan |
|---|---|---|
| Frontend Flutter (`lib/`, `test/`) | **0** | Tidak ada perubahan; menunggu persetujuan & implementasi endpoint backend agar tidak membuat solusi palsu. |
| Backend Laravel (`presensi-prj-api`) | **0** | Sesuai batasan (read-only). |
| Dokumentasi | **1** | `TAHAP_6F_BUGFIX_HR_LAMPIRAN_PENGAJUAN.md` (laporan ini). |

---

## 6. Hasil Pengujian

### A. Baseline Frontend Flutter (Terverifikasi)
| Pemeriksaan | Perintah | Hasil |
|---|---|---|
| Format Kode | `dart format --output=none --set-exit-if-changed lib test` | **PASS** (`108 files, 0 changed`) |
| Static Analysis | `flutter analyze` | **PASS** (`No issues found!`) |
| Automated Tests | `flutter test` | **PASS** (`150/150 All tests passed!`) |

### B. Skenario Uji Lampiran HR (Status Aktual)
| No | Skenario Pengujian | Status | Keterangan |
|---|---|---|---|
| 1 | Preview lampiran JPG/JPEG/PNG oleh HR | **BLOCKED** | Menunggu endpoint `GET /api/leave-requests/{id}/attachment` di Laravel. |
| 2 | Membuka lampiran PDF oleh HR | **BLOCKED** | Menunggu endpoint `GET /api/leave-requests/{id}/attachment` di Laravel. |
| 3 | File tidak ditemukan mengembalikan pesan jelas (`404`) | **BLOCKED** | Menunggu endpoint backend. |
| 4 | Request tanpa autentikasi ditolak (`401`) | **BLOCKED** | Menunggu endpoint backend. |
| 5 | HR menyetujui/menolak setelah melihat lampiran | **BLOCKED** | Menunggu endpoint backend & integrasi UI. |
| 6 | Role Karyawan ditolak mengakses lampiran karyawan lain (`403`) | **BLOCKED** | Menunggu endpoint backend. |

---

## 7. Langkah Selanjutnya (Menunggu Persetujuan Anda)

Mohon konfirmasi untuk:
1. Menambahkan endpoint terautentikasi `GET /api/leave-requests/{id}/attachment` pada project backend Laravel (`presensi-prj-api`) sesuai spesifikasi di Bagian 3 (dikerjakan di percakapan backend Laravel Anda, atau dengan izin eksplisit Anda).
2. Setelah endpoint backend aktif, saya akan segera mengimplementasikan tombol **Lihat Lampiran** (preview JPG/JPEG/PNG zoomable & pembuka/simpan PDF) + **Unduh Lampiran** di Flutter lengkap dengan pengujian otomatis dan uji live akun HR.
