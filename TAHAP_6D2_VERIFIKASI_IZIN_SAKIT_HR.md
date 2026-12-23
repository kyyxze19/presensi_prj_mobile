# LAPORAN TAHAP 6D.2 — IMPLEMENTASI VERIFIKASI PENGAJUAN IZIN & SAKIT HR

**Project:** Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Fokus:** Frontend Flutter (Backend Laravel hanya diperiksa read-only sebagai acuan kontrak API; tidak ada perubahan pada Laravel maupun database MySQL)  
**Status Teknis Frontend:** Selesai pada level implementasi & pengujian otomatis (`flutter analyze` 0 issues, `74/74` Flutter tests lulus menggunakan `MockClient`; uji E2E langsung ke server Laravel & perangkat Android fisik belum dijalankan dalam sesi ini).

---

## 1. Hasil Audit API & Codebase

Audit dilakukan pada `HrShell`, `LeaveRequestModel`, `LeaveRequestService`, `ApiClient`, `ApiConfig`, serta pemeriksaan read-only pada `LeaveRequestController.php` backend Laravel:

1. **Verifikasi Kontrak Backend (`LeaveRequestController.php`)**
   - `GET /api/leave-requests`:
     - Eager relations: `['employee.department', 'verifier:id_user,username,role']`.
     - Query params: `id_employee`, `jenis_pengajuan` (`Izin`|`Sakit`), `status_pengajuan` (`Menunggu`|`Disetujui`|`Ditolak`), `tanggal_mulai` (`YYYY-MM-DD`), `tanggal_selesai` (`YYYY-MM-DD`), `page`, `per_page` (`1..100`, default `15`).
     - Untuk role `hr`, backend mengembalikan pengajuan seluruh karyawan dalam format paginator Laravel di dalam `data`.
   - `GET /api/leave-requests/{id}`:
     - Mengembalikan detail 1 pengajuan beserta `employee.department` dan `verifier`.
   - `POST /api/leave-requests/{id}/approve` (**khusus `role:hr`**):
     - Validasi request: `'catatan_hr' => ['nullable', 'string', 'max:1000']`.
     - Response `200 OK`: `{ "message": "Pengajuan {jenis} berhasil disetujui dan disinkronkan ke data presensi.", "synced_attendance_dates": [...], "data": { ... } }`.
     - Error: `401`, `403`, `404` (`Pengajuan izin/sakit tidak ditemukan.`), `422` (misal status sudah diproses atau catatan > 1000 karakter), `500`.
   - `POST /api/leave-requests/{id}/reject` (**khusus `role:hr`**):
     - Validasi request: `'catatan_hr' => ['nullable', 'string', 'max:1000']` (catatan HR bersifat opsional di backend, maksimal 1000 karakter).
     - Response `200 OK`: `{ "message": "Pengajuan {jenis} berhasil ditolak.", "data": { ... } }`.
     - Error: `401`, `403`, `404`, `422`, `500`.

2. **Temuan Kesenjangan Frontend Sebelum 6D.2**
   - `ApiConfig` belum memiliki `leaveRequestApproveUrl(id)` dan `leaveRequestRejectUrl(id)`.
   - `LeaveRequestModel` belum mem-parsing `employee_code` dan `department.nama_departemen` dari relasi `employee`.
   - `LeaveRequestService` belum mendukung parameter `tanggalMulai`/`tanggalSelesai` langsung serta belum memiliki method `approveLeaveRequest()` dan `rejectLeaveRequest()`.
   - Menu **Verifikasi Izin & Sakit** pada tab Verifikasi di `HrShell` masih berupa placeholder bertanda `Tahap 6D.2`.

---

## 2. Endpoint & Payload Aktual

| Operasi | Method & Endpoint | Payload / Query Aktual |
|---|---|---|
| Daftar Pengajuan HR | `GET /api/leave-requests` | Query: `jenis_pengajuan`, `status_pengajuan`, `tanggal_mulai`, `tanggal_selesai`, `page`, `per_page` |
| Detail Pengajuan | `GET /api/leave-requests/{id}` | Path `id` |
| Persetujuan HR | `POST /api/leave-requests/{id}/approve` | JSON: `{ "catatan_hr": "..." }` (opsional, maks. 1000 karakter; `{}` bila kosong) |
| Penolakan HR | `POST /api/leave-requests/{id}/reject` | JSON: `{ "catatan_hr": "..." }` (opsional, maks. 1000 karakter; `{}` bila kosong) |

---

## 3. Daftar Fitur yang Dibuat

1. **Halaman Verifikasi Pengajuan Izin & Sakit HR (`HrLeaveVerificationScreen`)**
   - **Daftar Pengajuan Seluruh Karyawan:** Kartu vertikal responsif Android menampilkan nama karyawan, kode karyawan, departemen, badge jenis (`Izin`/`Sakit`), badge status (`Menunggu`/`Disetujui`/`Ditolak`), rentang tanggal & jumlah hari, alasan, tanggal pengajuan, nama lampiran (jika ada), dan catatan HR (jika ada).
   - **Filter & Pagination:**
     - Filter chip **Jenis** (`Semua`, `Izin`, `Sakit`).
     - Filter chip **Status** (`Semua`, `Menunggu`, `Disetujui`, `Ditolak`).
     - Filter rentang tanggal **Dari** (`tanggal_mulai`) & **Sampai** (`tanggal_selesai`) dengan tombol hapus filter tanggal.
     - Pagination (`Hal. X / Y`, `Total N data`, tombol `Sebelumnya` / `Berikutnya`).
     - Setiap perubahan filter mengembalikan halaman ke `page = 1`.
   - **Detail Pengajuan (`_HrLeaveDetailSheet`):**
     - Mengambil detail terbaru via `GET /api/leave-requests/{id}` (fallback aman ke data ringkas bila gagal).
     - Menampilkan identitas karyawan, jenis, tanggal mulai & selesai, durasi, tanggal pengajuan, alasan lengkap, kotak **Lampiran Pendukung** (nama file & path dari API bila tersedia), status, verifikator HR & waktu verifikasi, serta catatan HR.
   - **Persetujuan & Penolakan (`_LeaveDecisionDialog`):**
     - Tombol **Setujui** & **Tolak** **HANYA** tampil untuk pengajuan berstatus **`Menunggu`** (baik di kartu maupun di modal detail).
     - Dialog konfirmasi dilengkapi input `Catatan HR (Opsional)` (`maxLength: 1000`), indikator loading saat submit, penanganan error (`401`, `403`, `404`, `422`, `429`, `500+`, offline/timeout) langsung di dialog, notifikasi sukses (beserta jumlah tanggal tersinkronisasi untuk persetujuan), serta **auto-refresh** daftar & detail setelah keputusan berhasil.
   - **RBAC Ketat:** Guard `if (!widget.user.isHr)` menolak akses untuk role `admin` dan `karyawan` dengan layar `Akses Khusus Role HR`. Sisi Karyawan (`LeaveRequestsScreen`) tetap tidak memiliki tombol approve/reject.

2. **Integrasi `HrShell` & `AuthGate`**
   - Menu **Verifikasi Izin & Sakit** pada tab Verifikasi `HrShell` kini aktif dan menavigasi ke `HrLeaveVerificationScreen` memakai `LeaveRequestService` bersama berbasis `ApiClient`.

---

## 4. Daftar File Baru dan File yang Diubah

### File Baru
1. `lib/screens/hr/hr_leave_verification_screen.dart` — Layar verifikasi izin & sakit HR, modal detail + lampiran, dan dialog konfirmasi persetujuan/penolakan.
2. `test/tahap_6d2_test.dart` — Suite pengujian otomatis mencakup seluruh 14 poin pengujian Bagian 6.
3. `TAHAP_6D2_VERIFIKASI_IZIN_SAKIT_HR.md` — Laporan ini.

### File Diubah
1. `lib/core/config/api_config.dart` — Penambahan `leaveRequestApproveUrl(id)` dan `leaveRequestRejectUrl(id)`.
2. `lib/models/leave_request_model.dart` — Penambahan `employeeCode`, `departmentName`, dan getter `displayEmployeeName`.
3. `lib/services/leave_request_service.dart` — Penambahan filter eksplisit `tanggalMulai`, `tanggalSelesai`, `idEmployee` pada `fetchLeaveRequests()`, field `syncedAttendanceDates` pada `LeaveRequestDetailResult`, serta method `approveLeaveRequest()` dan `rejectLeaveRequest()`.
4. `lib/screens/hr/hr_screens.dart` — Export `hr_leave_verification_screen.dart`.
5. `lib/screens/shells/hr_shell.dart` — Aktivasi menu **Verifikasi Izin & Sakit** pada tab Verifikasi dan injeksi `LeaveRequestService`.
6. `lib/main.dart` — Injeksi `sharedLeaveRequestService` ke `HrShell`.

---

## 5. Hasil Pengujian & Verifikasi Teknis

| Pemeriksaan | Perintah | Hasil |
|---|---|---|
| Formatting | `dart format` | **PASS** — seluruh file baru & diubah terformat rapi |
| Static Analysis | `flutter analyze` | **PASS** — `No issues found! (ran in 8.0s)` |
| Unit & Widget Tests | `flutter test` | **PASS** — **`74/74` tests passed** (68 test lama Tahap 6B–6D.1 + 6 test suite Tahap 6D.2 mencakup seluruh 14 poin pengujian Bagian 6) |

### Cakupan 14 Poin Pengujian di `test/tahap_6d2_test.dart`
1. Parsing `LeaveRequestModel` lengkap (`employeeCode`, `departmentName`, `lampiran`, `catatan_hr`, `verifier`).
2. Request `GET /api/leave-requests` beserta parameter query filter & paginator.
3. Filter jenis pengajuan (`Sakit` -> `jenis_pengajuan=Sakit`, `page=1`).
4. Filter status (`Menunggu` -> `status_pengajuan=Menunggu`, `page=1`).
5. Pagination (`Hal. 1 / 2` <-> `Hal. 2 / 2`) + pengecekan status non-`Menunggu` tidak menampilkan tombol `Setujui`/`Tolak`.
6. Detail pengajuan (`GET /api/leave-requests/{id}`).
7. Tampilan kotak `Lampiran Pendukung` (nama file & path dari API).
8. Dialog persetujuan (`POST /leave-requests/{id}/approve` + `catatan_hr` + `synced_attendance_dates`).
9. Dialog penolakan (`POST /leave-requests/{id}/reject` + `catatan_hr`).
10. Loading state (`Memuat daftar pengajuan...`).
11. Empty state (`Tidak Ada Pengajuan` + `Reset Filter`).
12. Error state & retry (`Gagal Memuat Pengajuan` + `Coba Lagi`).
13. RBAC HR (role `admin` & `karyawan` ditolak; `HrShell` tab Verifikasi membuka `HrLeaveVerificationScreen`).
14. Refresh daftar & detail otomatis setelah keputusan approve/reject berhasil.

---

## 6. Kendala yang Belum Selesai & Catatan E2E

1. **Verifikasi E2E Belum Dijalankan:** Seluruh pengujian pada sesi ini menggunakan `MockClient` di Flutter test suite. Uji integrasi *end-to-end* langsung terhadap server Laravel lokal (`http://192.168.1.157:8000/api`) dan database MySQL (termasuk verifikasi sinkronisasi `synced_attendance_dates` ke tabel `attendances` setelah HR menekan Setujui) belum dijalankan pada perangkat Android fisik dan tetap perlu diuji saat QA langsung.
2. **Unduh / Pratinjau File Lampiran:** Saat ini layar menampilkan metadata lampiran yang dikembalikan API (`attachmentFileName` & `lampiran_path`). Pembukaan file PDF/gambar dari server dapat ditambahkan pada tahap finalisasi bila endpoint/URL unduhan publik atau terautentikasi telah dipastikan untuk klien mobile.
3. **Batas Tahap:** Sesuai instruksi, pengembangan berhenti di **Tahap 6D.2** dan belum melangkah ke **Tahap 6D.3 (Persetujuan Lembur HR)**.
