# LAPORAN IMPLEMENTASI TAHAP 6D.3 — PERSETUJUAN LEMBUR HR

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Scope**: Frontend Flutter Only (Backend Laravel & Database MySQL tidak diubah — hanya dirujuk secara read-only)  
**Basis Acuan**: Tahap 6B (Core, Auth, RBAC), Tahap 6C.1–6C.4 (Modul Karyawan), Tahap 6D.1 (Monitoring Presensi Harian HR), Tahap 6D.2 (Verifikasi Pengajuan Izin & Sakit HR), serta `OvertimeController.php` Laravel.

---

## 1. Hasil Audit API & Kode Aktual (Read-Only Reference)

Audit dilakukan terhadap `C:\NewLaragon\laragonFresh\www\presensi-prj-api\app\Http\Controllers\Api\OvertimeController.php` dan file Flutter terkait (`lib/core/network/api_client.dart`, `lib/core/config/api_config.dart`, `lib/models/overtime_model.dart`, `lib/services/overtime_service.dart`, `lib/screens/shells/hr_shell.dart`).

### Temuan Audit Penting
1. **Struktur Paginator pada `GET /api/overtimes`**:
   - Berbeda dengan paginator standar Laravel di endpoint lain (yang meletakkan `current_page`/`last_page` di root atau dalam `data`), `OvertimeController@index` mengembalikan metadata pagination di dalam objek **`meta`** pada level root (`meta.current_page`, `meta.last_page`, `meta.per_page`, `meta.total`), sedangkan `data` berisi array `List` item lembur.
   - Sebelumnya `ApiResponse.extractPaginationMeta()` di `lib/core/network/api_client.dart` belum memeriksa objek `jsonMap['meta']`. Perluasan parser `meta` ditambahkan agar pagination berjalan konsisten untuk `/api/overtimes` maupun endpoint lain yang memakai format `meta`.
2. **Parameter Filter Aktual `GET /api/overtimes`**:
   - Backend mendukung `id_employee` (khusus Admin/HR), `status` (atau alias `status_overtime`: `Menunggu`, `Disetujui`, `Ditolak`), `tanggal_mulai` (`YYYY-MM-DD`), `tanggal_selesai` (`YYYY-MM-DD`), `page`, dan `per_page` (`1..100`, default `15`).
   - Backend **tidak** menyediakan parameter filter `id_department` pada `/api/overtimes`. Oleh karena itu, frontend tidak mengarang parameter `id_department` dan hanya mengirim parameter filter yang benar-benar didukung backend (`status`, `id_employee`, `tanggal_mulai`, `tanggal_selesai`, `page`, `per_page`).
3. **Eager Loading Relasi**:
   - `OvertimeController@index` dan `show` memuat relasi `attendance.employee`, `attendance.location`, dan `approver:id_user,username,role`.
   - `OvertimeModel` sebelumnya belum mem-parsing `id_employee`, `employee_code`, `nama_karyawan`, `department`/`unit_kerja`, `position`/`jabatan`, serta `approver.role`.
4. **Aturan Persetujuan & Penolakan (`approve` & `reject`)**:
   - Kedua endpoint aksi **hanya boleh dijalankan oleh role `hr`** (`403` jika selain HR; Admin tetap dapat melihat daftar & detail read-only via `GET /api/overtimes` dan `GET /api/overtimes/{id}`).
   - Hanya record dengan `status_overtime === 'Menunggu'` yang boleh disetujui/ditolak; jika status sudah `Disetujui` atau `Ditolak`, backend mengembalikan `HTTP 422`.
   - **Approve**: `durasi_disetujui_menit` **wajib** (`required|integer|min:1`), dan backend menolak (`422`) jika melebihi `durasi_potensi_menit`. Field `catatan_hr` **opsional** (`nullable|string|max:1000`, disimpan ke kolom `catatan_admin` di database; backend juga menerima alias lama `catatan_admin` dengan prioritas `catatan_hr`).
   - **Reject**: `catatan_hr` **opsional** (`nullable|string|max:1000`). Backend otomatis mengatur `durasi_disetujui_menit = 0` dan `status_overtime = 'Ditolak'`.

---

## 2. Kontrak Endpoint & Payload Aktual

| Operasi | Method & Endpoint | RBAC Backend | Request Query / Body | Response Sukses (`200 OK`) |
| :--- | :--- | :--- | :--- | :--- |
| Daftar Lembur | `GET /api/overtimes` | HR & Admin (semua karyawan), Karyawan (milik sendiri) | Query: `status`, `id_employee`, `tanggal_mulai`, `tanggal_selesai`, `page`, `per_page` | `{ "message", "summary": { "total_records", "total_potensi_menit", "total_disetujui_menit" }, "meta": { "current_page", "last_page", "per_page", "total" }, "data": [...] }` |
| Detail Lembur | `GET /api/overtimes/{id}` | HR & Admin (semua), Karyawan (milik sendiri; lain `403`) | Path: `id` | `{ "message", "data": { ...OvertimeRecord + attendance.employee + attendance.location + approver } }` |
| Setujui Lembur | `POST /api/overtimes/{id}/approve` | **Khusus HR** (`403` untuk Admin/Karyawan) | JSON: `{ "durasi_disetujui_menit": int (1..durasi_potensi_menit), "catatan_hr": string? (<=1000) }` | `{ "message": "Catatan lembur berhasil disetujui.", "data": { ... } }` |
| Tolak Lembur | `POST /api/overtimes/{id}/reject` | **Khusus HR** (`403` untuk Admin/Karyawan) | JSON: `{ "catatan_hr": string? (<=1000) }` | `{ "message": "Catatan lembur berhasil ditolak.", "data": { ... } }` |
| Direktori Karyawan (Filter) | `GET /api/employees` | HR & Admin | Query: `per_page=100` (via `HrDirectoryService`) | Daftar karyawan untuk dropdown filter `id_employee` |

---

## 3. Daftar Fitur yang Dibuat

1. **Ringkasan Statistik Lembur (`summary`)**:
   - Menampilkan `Total Catatan`, `Total Potensi`, dan `Total Disetujui` langsung dari objek `summary` respons API tanpa angka dummy.
2. **Filter & Pagination**:
   - Filter **Status** (`Semua`, `Menunggu`, `Disetujui`, `Ditolak`) via choice chips.
   - Filter **Rentang Tanggal** (`Dari` & `Sampai` via DatePicker) lengkap dengan tombol reset tanggal & validasi urutan tanggal otomatis.
   - Filter **Karyawan** via dropdown dari `HrDirectoryService.fetchEmployees()` (mengirim `id_employee`).
   - Kontrol **Pagination** (`Hal. X / Y`, `Total N data`, tombol `Sebelumnya` & `Berikutnya`) yang mempertahankan seluruh filter aktif dan selalu reset ke `page = 1` setiap kali filter berubah.
3. **Daftar Kartu Lembur HR (`HrOvertimeApprovalScreen`)**:
   - Kartu vertikal ramah layar Android menampilkan: nama & kode karyawan, departemen/jabatan (jika tersedia), badge status (`Menunggu`, `Disetujui`, `Ditolak`), tanggal presensi, jam masuk & jam pulang presensi, durasi lembur potensial, durasi lembur disetujui, catatan HR/Admin (jika tersedia), serta tombol aksi cepat `Tolak` dan `Setujui` **hanya** untuk role `hr` pada status `Menunggu`.
4. **Detail Lembur (`_HrOvertimeDetailSheet`)**:
   - Memanggil `GET /api/overtimes/{id}` saat kartu dipilih, menampilkan identitas karyawan lengkap, info presensi terkait (tanggal, jam masuk/pulang, lokasi), rentang waktu & durasi lembur potensial, durasi disetujui, status, catatan HR/Admin, serta info verifikator (`approverName` + `approverRole`) jika sudah diputuskan.
   - Menyediakan tombol `Tolak` / `Setujui` di footer sheet khusus role `hr` jika status masih `Menunggu`.
5. **Dialog Persetujuan (`_OvertimeApproveDialog`)**:
   - Pre-fill otomatis nilai input `durasi_disetujui_menit` dengan `durasiPotensiMenit` karyawan.
   - Validasi klien via `OvertimeApprovalValidator.validateApprovedMinutes()` (wajib isi, bilangan bulat, minimal `1` menit, dan tidak boleh melebihi `durasi_potensi_menit`) serta `validateCatatanHr()` (opsional, maksimal `1000` karakter).
   - Menampilkan indikator loading saat submit, menangani error `401/403/422/429/500+/offline`, dan langsung me-refresh daftar serta detail setelah sukses.
6. **Dialog Penolakan (`_OvertimeRejectDialog`)**:
   - Dialog konfirmasi penolakan dengan informasi bahwa durasi disetujui akan dicatat `0` menit dan status menjadi `Ditolak`.
   - Input `catatan_hr` opsional (maksimal `1000` karakter), indikator loading, error handling, dan auto-refresh setelah sukses.
7. **Penegakan RBAC Ketat**:
   - **HR**: akses penuh (lihat daftar/detail + tombol Setujui & Tolak untuk status `Menunggu`).
   - **Admin**: tampilan read-only dengan banner informasi *"Mode Hanya Lihat (Admin): Persetujuan atau penolakan lembur merupakan kewenangan khusus HR."* tanpa tombol Setujui/Tolak.
   - **Karyawan**: ditolak di layar HR (`Akses Khusus HR / Admin`); karyawan tetap menggunakan `OvertimeHistoryScreen` untuk riwayat lembur pribadinya.
8. **Aktivasi Navigasi `HrShell`**:
   - Menu **Persetujuan Lembur** di tab **Verifikasi** pada `HrShell` diaktifkan dan dihubungkan langsung ke `HrOvertimeApprovalScreen` (seluruh 3 menu di Tab Verifikasi kini 100% aktif).

---

## 4. Daftar File Baru & File yang Diubah

### File Baru
- `lib/screens/hr/hr_overtime_approval_screen.dart` — Halaman Persetujuan Lembur HR (`HrOvertimeApprovalScreen`, `_HrOvertimeDetailSheet`, `_OvertimeApproveDialog`, `_OvertimeRejectDialog`).
- `test/tahap_6d3_test.dart` — Suite pengujian komprehensif Tahap 6D.3 (mencakup seluruh 14 poin pengujian yang diminta).
- `TAHAP_6D3_PERSETUJUAN_LEMBUR_HR.md` — Laporan implementasi Tahap 6D.3 ini.

### File Diubah
- `lib/core/network/api_client.dart` — Memperluas `ApiResponse.extractPaginationMeta()` agar mendukung metadata pagination di dalam objek root `meta` (format `OvertimeController@index`) serta melengkapi braces lint pada `_parseMissingFeatures`.
- `lib/core/config/api_config.dart` — Menambahkan `overtimeApproveUrl(int id)` dan `overtimeRejectUrl(int id)`.
- `lib/models/overtime_model.dart` — Menambahkan `OvertimeApprovalValidator` (`validateApprovedMinutes`, `validateCatatanHr`) serta memperluas field & getter pada `OvertimeModel` (`idEmployee`, `employeeName`, `employeeCode`, `departmentName`, `positionName`, `approverRole`, `displayEmployeeName`, `formattedJamMasukAttendance`, `formattedJamPulangAttendance`).
- `lib/services/overtime_service.dart` — Memperluas `fetchOvertimes()` dengan parameter `idEmployee`, `tanggalMulai`, `tanggalSelesai`; menambahkan `fieldErrors` pada `OvertimeDetailResult`; menambahkan method `approveOvertime()` dan `rejectOvertime()` dengan pra-validasi lokal.
- `lib/screens/hr/hr_screens.dart` — Mengekspor `hr_overtime_approval_screen.dart`.
- `lib/screens/shells/hr_shell.dart` — Injeksi opsional `OvertimeService`, navigasi `_openOvertimeApproval()`, dan mengaktifkan item **Persetujuan Lembur** pada tab **Verifikasi**.
- `lib/main.dart` — Meneruskan `sharedOvertimeService` ke `HrShell` pada `AuthGate`.

---

## 5. Hasil Pengujian

Seluruh perintah verifikasi dijalankan langsung di root workspace Flutter:

| Perintah | Hasil | Keterangan |
| :--- | :--- | :--- |
| `dart format lib test` | **PASS** | 0 file berubah setelah format final |
| `flutter analyze` | **PASS** | `No issues found! (ran in 5.9s)` |
| `flutter test` | **PASS** | **80 / 80 All tests passed!** (seluruh test lama + 6 grup test baru Tahap 6D.3) |

### Rincian Cakupan Pengujian Tahap 6D.3 (`test/tahap_6d3_test.dart`)
1. Parsing model `OvertimeModel` & `OvertimeSummaryModel` (identitas karyawan, kode, departemen, jabatan, jam masuk/pulang presensi, durasi potensi/disetujui, approver + role).
2. Validasi durasi lembur (`OvertimeApprovalValidator.validateApprovedMinutes`: kosong, non-angka, `< 1`, `> durasi_potensi_menit`, valid) dan validasi panjang `catatan_hr` (`<= 1000`).
3. Request service `GET /api/overtimes` beserta query filter (`status`, `id_employee`, `tanggal_mulai`, `tanggal_selesai`, `page`, `per_page`) dan parsing objek root `meta` pagination.
4. Request `POST /api/overtimes/{id}/approve` (payload `durasi_disetujui_menit` + `catatan_hr`), `POST /api/overtimes/{id}/reject` (payload `catatan_hr`), penanganan `HTTP 422`, `HTTP 403`, dan pra-validasi klien sebelum network call.
5. Loading state (`CircularProgressIndicator`) saat fetch belum selesai.
6. Filter status & filter tanggal (`tanggal_mulai` & `tanggal_selesai`) + reset pagination ke `page = 1`.
7. Pagination (`Hal. 1 / 2` -> tombol `Berikutnya` -> `Hal. 2 / 2` dengan query `page=2`).
8. Detail bottom sheet (`GET /api/overtimes/{id}` menampilkan detail presensi & lokasi).
9. Dialog persetujuan (`_OvertimeApproveDialog`): validasi gagal saat durasi melebihi durasi potensi, submit sukses saat valid, serta auto-refresh daftar setelah keputusan.
10. Dialog penolakan (`_OvertimeRejectDialog`): submit `POST /reject` dan auto-refresh daftar setelah keputusan.
11. Empty state (`Belum ada catatan lembur`).
12. Error state (`500`/offline) dan tombol `Coba Lagi` (retry sukses).
13. RBAC: Karyawan diblokir (`Akses Khusus HR / Admin`), Admin read-only (data tampil, banner read-only tampil, tanpa tombol Setujui/Tolak), HR akses penuh + navigasi langsung dari tab Verifikasi di `HrShell`.

---

## 6. Kendala & Solusi Selama Implementasi

1. **Format Paginator `meta` pada `OvertimeController@index`**:
   - *Kendala*: Endpoint `/api/overtimes` meletakkan `current_page` & `last_page` di dalam key `meta`, bukan di root atau `data`.
   - *Solusi*: Memperluas `ApiResponse.extractPaginationMeta()` di `api_client.dart` agar juga membaca `jsonMap['meta']`.
2. **Lint `curly_braces_in_flow_control_structures`**:
   - *Kendala*: `dart format` memecah `if (...) return const [];` menjadi dua baris di `api_client.dart`, memicu info analyzer.
   - *Solusi*: Membungkus body dengan `{ return const []; }` hingga `flutter analyze` kembali `0 issues`.
3. **Reuse State pada Widget Test RBAC**:
   - *Kendala*: Penggantian widget `HrOvertimeApprovalScreen` dengan user berbeda secara berurutan tanpa `Key` membuat Flutter memakai ulang `State` lama sehingga `initState()` tidak dipanggil ulang.
   - *Solusi*: Memberikan `ValueKey` berbeda pada skenario pengujian Admin vs Karyawan di `test/tahap_6d3_test.dart`.

---

## 7. Catatan E2E yang Belum Dijalankan

- Seluruh pengujian pada tahap ini dijalankan menggunakan `MockClient` (`package:http/testing.dart`) berdasarkan kontrak aktual `OvertimeController.php`.
- **Pengujian End-to-End (E2E) langsung** terhadap server Laravel aktif (`http://192.168.1.157:8000/api`) dan perangkat/emulator Android **belum dijalankan** pada sesi ini.
- Skenario E2E yang perlu diverifikasi saat uji perangkat langsung:
  1. Login akun HR aktual -> buka Tab Verifikasi -> Persetujuan Lembur -> verifikasi daftar & ringkasan `summary` dari database `presensi_prj`.
  2. Uji filter Status, Karyawan (`id_employee`), dan Rentang Tanggal (`tanggal_mulai`–`tanggal_selesai`) + pindah halaman pagination.
  3. Uji Setujui lembur (durasi penuh & durasi parsial `< durasi_potensi_menit`) serta Tolak lembur dengan/tanpa `catatan_hr`, lalu cek perubahan di sisi Karyawan (`OvertimeHistoryScreen`) dan database.
  4. Login akun Admin aktual -> pastikan mode read-only (tidak ada tombol Setujui/Tolak) dan backend mengembalikan `403` jika endpoint approve/reject dipanggil oleh non-HR.
