# TAHAP 6F — LAPORAN INTEGRASI FLUTTER PREVIEW & DOWNLOAD LAMPIRAN IZIN/SAKIT

**Proyek:** Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Workspace Flutter:** `C:\Users\yusti\OneDrive\Documents\SEMESTER 7\SISTEM ANDROID TUGAS AKHIR\presensi_prj_mobile`  
**Referensi Backend (Read-Only):** `C:\NewLaragon\laragonFresh\www\presensi-prj-api`  
**Status Backend:** Tidak diubah (endpoint `GET /api/leave-requests/{id}/attachment` sudah tersedia)  
**Penambahan Dependency Baru:** **Tidak ada** (`pubspec.yaml` tidak diubah)

---

## 1. Ringkasan Implementasi

Halaman **Verifikasi Izin & Sakit HR** (`lib/screens/hr/hr_leave_verification_screen.dart`) telah diperbarui sehingga HR dapat **melihat pratinjau** (JPG/JPEG, PNG, PDF) dan **mengunduh** bukti lampiran pengajuan karyawan secara aman dan terautentikasi sebelum menyetujui atau menolak pengajuan.

### Poin Utama Solusi
1. **Integrasi API Terautentikasi (`ApiClient.downloadBytes`)**:
   - Mode pratinjau: `GET /api/leave-requests/{id}/attachment` dengan header `Authorization: Bearer <Sanctum Token>`.
   - Mode unduh: `GET /api/leave-requests/{id}/attachment?download=1` dengan header `Authorization: Bearer <Sanctum Token>`.
   - Menggunakan ID pengajuan (`id_leave_request`), tidak pernah mengakses `/storage/...`, tidak pernah menampilkan path internal server sebagai URL, dan tidak pernah mengirim atau mencatat token ke log maupun aplikasi eksternal.
2. **Pratinjau Gambar (JPG/JPEG & PNG)**:
   - Bytes gambar dirender langsung di memori menggunakan `Image.memory(bytes)` di dalam `InteractiveViewer` (mendukung zoom & pan).
   - Dilengkapi indikator loading, penanganan error HTTP `401`, `403`, `404`, `415`, `500+`, tombol **Unduh**, tombol **Coba Lagi**, serta tombol **Tutup** yang mengembalikan HR tepat ke detail pengajuan (tombol **Setujui** & **Tolak** tetap tersedia dan aktif).
3. **Pratinjau PDF In-App Tanpa Dependency Baru (Zero New Packages)**:
   - Menggunakan `android.graphics.pdf.PdfRenderer` bawaan Android SDK (API 21+) melalui `MethodChannel('presensi_prj/pdf_renderer')` di `MainActivity.kt`.
   - Bytes PDF yang sudah terautentikasi hanya ditulis sementara ke `applicationContext.cacheDir` (privat aplikasi) dan **selalu dihapus di blok `finally`**, lalu tiap halaman dirender sebagai gambar in-memory yang dapat di-scroll dan diperbesar (`InteractiveViewer`) di dalam aplikasi.
4. **Unduh Lampiran Aman**:
   - Nama file diekstrak dari header `Content-Disposition` (mendukung `filename*` RFC 5987 & `filename="..."`, dengan sanitasi nama file dan fallback aman).
   - Penyimpanan file menggunakan `FilePicker.saveFile(...)` (Android SAF / lokasi pilihan pengguna — pola yang sama dengan `ReportService.saveExportedFile`) agar dokumen sensitif tidak disimpan bebas ke folder publik.
   - Menampilkan notifikasi sukses, batal, atau error (SnackBar + banner umpan balik pada lembar detail).
5. **Pengajuan Tanpa Lampiran**:
   - Menampilkan informasi jelas: *"Pengajuan ini tidak memiliki dokumen pendukung."* dan menyembunyikan tombol **Lihat Lampiran** serta **Unduh Lampiran**.

---

## 2. Daftar File yang Diubah & Dibuat

| Status | File | Deskripsi Perubahan |
|---|---|---|
| Diubah | `lib/core/config/api_config.dart` | Menambahkan helper `ApiConfig.leaveRequestAttachmentUrl(int id)` (`/api/leave-requests/{id}/attachment`). |
| Diubah | `lib/core/network/api_client.dart` | Menambahkan `ApiErrorType.unsupportedMediaType` dan pemetaan pesan standar untuk HTTP `415`. |
| Diubah | `lib/models/leave_request_model.dart` | Menambahkan getter `attachmentExtension`, `isPdfAttachment`, `isImageAttachment`, `attachmentTypeLabel`, serta model `LeaveAttachmentFile`. |
| Diubah | `lib/services/leave_request_service.dart` | Menambahkan `LeaveAttachmentResult`, `LeaveAttachmentSaver`, `saveAttachmentFile(...)`, dan `fetchAttachment(id, download: ...)` via `ApiClient.downloadBytes`. |
| Baru | `lib/services/pdf_preview_renderer.dart` | Wrapper Dart `MethodChannel('presensi_prj/pdf_renderer')`, `PdfRenderOutput`, `PdfRenderException`, dan typedef injectable `PdfPagesRenderer`. |
| Diubah | `android/app/src/main/kotlin/com/example/presensi_prj_mobile/MainActivity.kt` | Implementasi channel native `renderPdfPages` berbasis `android.graphics.pdf.PdfRenderer` pada background thread dengan pembersihan file cache sementara di `finally`. |
| Baru | `lib/widgets/leave_attachment_preview_dialog.dart` | Halaman pratinjau `LeaveAttachmentPreviewPage` untuk JPG/JPEG, PNG (`Image.memory` + `InteractiveViewer`), dan PDF multi-halaman in-app, tombol Unduh, Tutup, loading, dan error state 401/403/404/415/500. |
| Diubah | `lib/screens/hr/hr_leave_verification_screen.dart` | Mengubah blok Lampiran Pendukung di `_HrLeaveDetailSheet` menjadi komponen interaktif (nama file, badge jenis file, tombol **Lihat Lampiran** & **Unduh Lampiran**, status tanpa lampiran) tanpa menyingkap path internal server. |
| Diubah | `test/tahap_6d2_test.dart` | Memperbarui 1 assertion lama yang sebelumnya memeriksa raw path internal `leave_attachments/...` agar sesuai dengan tampilan interaktif baru yang aman. |
| Baru | `test/tahap_6f_leave_attachment_test.dart` | Suite pengujian otomatis untuk 10 skenario wajib lampiran HR. |

---

## 3. Verifikasi Kepatuhan Keamanan

| Aturan Keamanan | Status | Keterangan |
|---|---|---|
| Tidak membuka URL `/storage/...` | PASS | Seluruh request menggunakan `ApiConfig.leaveRequestAttachmentUrl(id)`. |
| Tidak mengirim request tanpa autentikasi | PASS | Seluruh request melewati `ApiClient.downloadBytes` dengan `Authorization: Bearer <token>`. |
| Tidak menampilkan path internal server sebagai URL | PASS | UI hanya menampilkan nama file (`attachmentFileName`) dan jenis file (`attachmentTypeLabel`). |
| Tidak menyimpan/mencetak token ke log | PASS | Tidak ada `print`/`debugPrint` token di seluruh alur lampiran. |
| Tidak mengirim token ke aplikasi eksternal | PASS | Gambar & PDF dirender in-app; unduhan menyimpan bytes via Android SAF. |
| Tidak mengubah Laravel, DB, RBAC, atau Naïve Bayes | PASS | Seluruh perubahan terbatas pada proyek Flutter frontend. |
| Tidak menambah dependency baru di `pubspec.yaml` | PASS | Menggunakan `http`, `file_picker`, dan native Android `PdfRenderer`. |

---

## 4. Hasil Pengujian Otomatis (`MockClient`)

Seluruh perintah kualitas dan pengujian otomatis telah dijalankan setelah perubahan final:

1. **`dart format --output=none --set-exit-if-changed lib test`**: **PASS** (`111 files, 0 changed`).
2. **`flutter analyze`**: **PASS** (`No issues found!`).
3. **`flutter test`**: **PASS** (**160/160 test lulus** — 150 test regresi lama + 10 test baru).

### Matriks 10 Skenario Uji Lampiran (`test/tahap_6f_leave_attachment_test.dart`)

| No | Skenario | Metode Uji | Status |
|---|---|---|---|
| 1 | HR preview JPG (`image/jpeg`, Bearer Token, `Image.memory` + `InteractiveViewer`) | Unit + Widget Test (`MockClient`) | **PASS** |
| 2 | HR preview PNG (`image/png`, `Image.memory` + `InteractiveViewer`) | Unit + Widget Test (`MockClient`) | **PASS** |
| 3 | HR preview PDF (`application/pdf`, multi-halaman in-app via `PdfPagesRenderer`) | Unit + Widget Test (`MockClient`) | **PASS** |
| 4 | HR download attachment (`?download=1`, `Content-Disposition` filename, `attachmentSaver`, notifikasi) | Unit + Widget Test (`MockClient`) | **PASS** |
| 5 | HTTP `401` (`Unauthenticated.`) | Unit + Widget Test (`MockClient`) | **PASS** |
| 6 | HTTP `403` (`Anda tidak memiliki izin mengakses lampiran pengajuan ini.`) | Unit + Widget Test (`MockClient`) | **PASS** |
| 7 | HTTP `404` (`File lampiran tidak ditemukan di server.`) | Unit + Widget Test (`MockClient`) | **PASS** |
| 8 | HTTP `415` (`Format file lampiran tidak didukung.`) | Unit + Widget Test (`MockClient`) | **PASS** |
| 9 | Pengajuan tanpa lampiran (menampilkan info tanpa dokumen, menyembunyikan tombol Lihat/Unduh, tidak memanggil `/attachment`) | Widget Test (`MockClient`) | **PASS** |
| 10 | HR tetap dapat **Setujui** dan **Tolak** pengajuan setelah membuka & menutup preview lampiran | Widget Test (`MockClient`) | **PASS** |

---

## 5. Status Kompilasi Android & Pengujian Perangkat Fisik (Live)

| Pengujian | Status | Detail Aktual |
|---|---|---|
| `flutter build apk --debug` (Kompilasi Kotlin `MainActivity.kt` + `PdfRenderer` + Flutter) | **PASS** | Berhasil menghasilkan `build\app\outputs\flutter-apk\app-debug.apk` tanpa error/warning Gradle maupun Kotlin. |
| Deteksi Perangkat Fisik (`flutter devices`) | **TERDETEKSI** | `SM S731B (mobile) • RRCYA00RFCL • android-arm64 • Android 17 (API 37)`. |
| Pengujian Live E2E Akun HR pada Perangkat Fisik (Server Laravel Aktif) | **BELUM DIEKSEKUSI OTOMATIS (MENUNGGU VERIFIKASI PENGGUNA)** | Kredensial akun HR bersifat privat sehingga agen tidak melakukan login live secara otomatis. Hasil di atas **bukan** klaim uji E2E live. |

### Checklist Uji Cepat di HP Android Fisik (`SM S731B`)
Jalankan `flutter run -d RRCYA00RFCL` dari root folder `presensi_prj_mobile`, lalu login sebagai akun **HR**:
1. Buka tab **Verifikasi → Verifikasi Izin & Sakit**.
2. Pilih pengajuan dengan lampiran **JPG/PNG** → ketuk **Lihat Lampiran** → coba pinch-to-zoom → ketuk **Unduh** → tutup preview → pastikan tombol **Setujui** & **Tolak** tetap berfungsi.
3. Pilih pengajuan dengan lampiran **PDF** → ketuk **Lihat Lampiran** → verifikasi halaman PDF terender in-app (`Halaman 1 / N`) → uji tombol **Unduh Lampiran**.
4. Pilih pengajuan **tanpa lampiran** → pastikan tampil *"Pengajuan ini tidak memiliki dokumen pendukung."* tanpa tombol Lihat/Unduh.
