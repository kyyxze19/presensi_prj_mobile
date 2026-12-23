# LAPORAN IMPLEMENTASI TAHAP 6D.4 — LAPORAN PRESENSI & KLASIFIKASI HR

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Scope**: Frontend Flutter Only (Backend Laravel & Database MySQL hanya diperiksa secara read-only — tidak ada satu baris pun file backend atau parameter model yang diubah)  
**Basis Acuan**: Tahap 6B (Core, Auth, RBAC), Tahap 6C.1–6C.4 (Modul Karyawan), Tahap 6D.1–6D.3 (Monitoring Presensi, Verifikasi Izin/Sakit, & Persetujuan Lembur HR), serta `ReportController.php`, `ReportService.php`, `ReportExportService.php`, `ClassificationController.php`, `GaussianNaiveBayesService.php`, dan `storage/app/models/gaussian_nb_parameters.json`.

---

## 1. Hasil Audit API & Kode Aktual (Read-Only Reference)

1. **Laporan Presensi & Klasifikasi (`ReportController.php` & `ReportService.php`)**:
   - `GET /api/reports/attendances` (Role: `admin`, `hr`): menerima parameter `bulan` (wajib, `1..12`), `tahun` (wajib, `2000..2100`), `id_department` (opsional), dan `id_employee` (opsional). Backend menggunakan filter periode bulanan (`bulan` + `tahun`) dan mengembalikan rentang aktual `tanggal_mulai`–`tanggal_selesai`, objek `summary` (`total_karyawan`, `total_hadir`, `total_terlambat`, `total_izin`, `total_sakit`, `total_alpha`, `total_durasi_jam_kerja`), serta array `data` berisi seluruh rekap `AttendanceSummary` beserta relasi `employee.department` & `employee.position`.
   - `GET /api/reports/classifications` (Role: `admin`, `hr`): menerima `bulan`, `tahun`, `id_department`, `id_employee`, dan `kelas_prediksi` (`Disiplin`, `Cukup Disiplin`, `Tidak Disiplin`). Mengembalikan `summary` (`total_karyawan_diklasifikasi`, `distribusi_kelas`), `disclaimer` prototipe, serta array `data` berisi `ClassificationResult` lengkap dengan `attendanceSummary.employee.department` & `position`.
   - Backend tidak menggunakan parameter `status_kehadiran` maupun `tanggal_mulai`/`tanggal_selesai` pada endpoint laporan bulanan, sehingga frontend tidak mengarang query parameter di luar kontrak backend.
2. **Ekspor CSV & PDF (`ReportExportService.php`)**:
   - `GET /api/reports/attendances/export` dan `GET /api/reports/classifications/export` benar-benar tersedia di backend dengan pembatasan **khusus role `hr`** (`throttle:30,1`), wajib parameter `format=csv|pdf`, menghasilkan UTF-8 BOM CSV (`text/csv; charset=UTF-8`) atau A4 landscape PDF (`application/pdf`) via DomPDF dengan header `Content-Disposition`.
3. **Klasifikasi & Evaluasi (`ClassificationController.php` & `GaussianNaiveBayesService.php`)**:
   - `GET /api/classifications` mendukung filter `bulan`, `tahun`, `id_employee`, `id_department`, `kelas_prediksi`, `per_page`, dan `page` (Laravel paginator).
   - `POST /api/classifications/classify` **khusus role `hr`** (`throttle:30,1`), menolak periode belum berakhir (`endOfMonth >= todayWib` -> HTTP `422`) dan menolak fitur bernilai `NULL` (`missing_features` / `rejected` -> HTTP `422`).
   - `GET /api/classifications/evaluation` (Role: `admin`, `hr`) mengembalikan `status`, `message`, `model_info`, `audit_data`, dan `evaluation: null`.
4. **Temuan Audit Frontend Sebelum Implementasi**:
   - `EmployeeBriefModel.fromJson` sebelumnya belum mem-parsing `employee_code`, `department.nama_departemen`, `unit_kerja`, dan `position.nama_jabatan`.
   - `ClassificationScreen` sebelumnya belum menampilkan kontrol pagination server (`page`), filter `kelas_prediksi`, maupun pra-validasi periode belum berakhir di dialog eksekusi.
   - Tab **Laporan** pada `HrShell` sebelumnya masih placeholder bertanda `Tahap 6D`.

---

## 2. Kontrak Endpoint & Payload Aktual

| Operasi | Method & Endpoint | RBAC Backend | Parameter Query / Body | Output Utama |
| :--- | :--- | :--- | :--- | :--- |
| Laporan Presensi Bulanan | `GET /api/reports/attendances` | Admin & HR | `bulan` (req), `tahun` (req), `id_department?`, `id_employee?` | `periode`, `tanggal_mulai`, `tanggal_selesai`, `summary`, `data[]` |
| Ekspor Laporan Presensi | `GET /api/reports/attendances/export` | **Khusus HR** (`throttle:30,1`) | `format=csv\|pdf` (req), `bulan`, `tahun`, `id_department?`, `id_employee?` | Binary CSV (UTF-8 BOM) / PDF (`laporan_presensi_YYYY-MM.*`) |
| Laporan Klasifikasi | `GET /api/reports/classifications` | Admin & HR | `bulan` (req), `tahun` (req), `id_department?`, `id_employee?`, `kelas_prediksi?` | `periode`, `summary.distribusi_kelas`, `disclaimer`, `data[]` |
| Ekspor Laporan Klasifikasi | `GET /api/reports/classifications/export` | **Khusus HR** (`throttle:30,1`) | `format=csv\|pdf` (req), `bulan`, `tahun`, `id_department?`, `id_employee?`, `kelas_prediksi?` | Binary CSV / PDF (`laporan_klasifikasi_YYYY-MM.*`) |
| Daftar Hasil Klasifikasi | `GET /api/classifications` | Semua role aktif (Karyawan: pribadi) | `bulan?`, `tahun?`, `id_employee?`, `id_department?`, `kelas_prediksi?`, `page?`, `per_page?` | Laravel Paginator `data` + `current_page`/`last_page`/`total` |
| Eksekusi Klasifikasi | `POST /api/classifications/classify` | **Khusus HR** (`throttle:30,1`) | `{ id_summary }` atau `{ periode, id_employee? }` atau `{ bulan, tahun, id_employee? }` | Prediksi kelas, `skor_log_posterior`, `probabilitas_posterior`, `features_used`, `warning`, `rejected[]` |
| Evaluasi Model | `GET /api/classifications/evaluation` | Admin & HR | - | `status`, `message`, `model_info`, `audit_data`, `evaluation` (`null`) |

---

## 3. Fitur Laporan HR yang Dibuat

1. **Laporan Presensi Bulanan (`HrAttendanceReportScreen`)**:
   - Filter Bulan & Tahun (menampilkan rentang `tanggal_mulai` s.d. `tanggal_selesai` dari backend), Departemen (`id_department`), dan Karyawan (`id_employee`) + tombol Reset.
   - Ringkasan statistik langsung dari `report.summary` backend: Total Karyawan, Total Hadir, Total Terlambat, Total Izin, Total Sakit, Total Alpha, dan Total Durasi Jam Kerja (tanpa angka dummy).
   - Kartu rincian per karyawan + pagination tampilan (`Hal. X / Y`, `Total N data`, `Sebelumnya`/`Berikutnya`) yang reset ke halaman 1 setiap filter berubah.
   - Bottom sheet detail per karyawan menampilkan identitas karyawan (`employee_code`, departemen, jabatan), periode, 5 fitur rekapitulasi (nilai `null` tampil `-`), keterlambatan, alpha, durasi jam kerja, dan total jam lembur.
   - Tombol **Ekspor CSV** dan **Ekspor PDF** (khusus role `hr`) menggunakan `ApiClient.downloadBytes()` dengan token Sanctum dan penyimpanan perangkat melalui `FilePicker.saveFile()` (`ReportService.saveExportedFile`).
2. **Laporan Klasifikasi Kedisiplinan (`HrClassificationReportScreen`)**:
   - Filter Bulan & Tahun (default bulan terakhir yang selesai), Departemen, Karyawan, dan chips **Kelas Prediksi** (`Semua`, `Disiplin`, `Cukup Disiplin`, `Tidak Disiplin`).
   - Banner disclaimer prototipe penelitian langsung dari `report.disclaimer`.
   - Kartu ringkasan distribusi 3 kelas (`Disiplin`, `Cukup Disiplin`, `Tidak Disiplin`) & total karyawan diklasifikasi dari `report.summary`.
   - Kartu hasil klasifikasi + bottom sheet detail (menampilkan 5 fitur penelitian, `skor_log_posterior`, `model_version`, dan tanggal klasifikasi) + tombol **Ekspor CSV** & **Ekspor PDF** khusus HR.
3. **Navigasi `HrShell` & `AdminShell`**:
   - Tab **Laporan** di `HrShell` kini 100% aktif tanpa placeholder `Tahap 6D`, menghubungkan **Laporan Presensi Bulanan** dan **Laporan Klasifikasi Kedisiplinan**.
   - Tab **Monitoring** di `AdminShell` juga mendapatkan akses read-only ke Laporan Presensi & Laporan Klasifikasi tanpa tombol ekspor CSV/PDF.

---

## 4. Implementasi Klasifikasi, Integritas Parameter Gaussian Naïve Bayes & Fitur Penelitian

### Integritas Parameter Gaussian Naïve Bayes (`prototype-1.0`)
Audit terhadap `C:\NewLaragon\laragonFresh\www\presensi-prj-api\storage\app\models\gaussian_nb_parameters.json` memastikan seluruh parameter **100% utuh dan tidak dimodifikasi**:
- `model_name`: `Gaussian Naive Bayes`, `model_version`: `prototype-1.0`
- Dataset latih: 125 baris berlabel kerja (Mei–Desember 2025) dengan distribusi timpang (`Disiplin`: 121, `Cukup Disiplin`: 3, `Tidak Disiplin`: 1)
- `class_prior`: `[0.024, 0.968, 0.008]` (`Cukup Disiplin`, `Disiplin`, `Tidak Disiplin`)
- `epsilon`: `1.9509636379355738e-07`, `var_smoothing`: `1e-09`
- Aturan keputusan: pilih kelas dengan nilai log-posterior terbesar.

### Lima Fitur Penelitian & Aturan Validasi
Frontend mempertahankan tepat 5 fitur penelitian sesuai `feature_order`:
1. **Jumlah Kehadiran** (`jumlah_kehadiran` — keterlambatan **tidak** ditambahkan ke jumlah kehadiran).
2. **Jumlah Izin** (`jumlah_izin`).
3. **Jumlah Sakit** (`jumlah_sakit`).
4. **Hari Kerja Terverifikasi** (`hari_kerja_terverifikasi`).
5. **Persentase Kehadiran** (`persentase_kehadiran` = `jumlah_kehadiran / hari_kerja_terverifikasi × 100`).

### Validasi Data NULL & Periode Klasifikasi
- **Preservasi NULL**: Seluruh 5 fitur pada `AttendanceSummaryModel` tetap nullable (`int?`/`double?`), tidak pernah diubah menjadi `0`, dan selalu ditampilkan sebagai `-` jika bernilai `null`. Ketika backend menolak klasifikasi karena fitur kosong (`HTTP 422`), dialog error menampilkan daftar `missing_features` (single) maupun `rejected[]` (batch).
- **Validasi Periode**: `ClassificationPeriodValidator.isCompletedPeriod()` dan `validatePeriod()` memverifikasi bahwa akhir bulan periode strictly lebih awal dari hari ini sebelum request dikirim di dialog eksekusi `ClassificationScreen`, selaras dengan validasi WIB di backend (`HTTP 422`).
- **Disclaimer Penelitian**: Banner prototipe di `ClassificationScreen`, detail bottom sheet, dan `HrClassificationReportScreen` menegaskan bahwa hasil klasifikasi merupakan **informasi pendukung evaluasi prototipe penelitian (`prototype-1.0`), bukan keputusan disiplin resmi perusahaan**.
- **Penyempurnaan `ClassificationScreen`**: Ditambahkan filter `kelas_prediksi` di dialog filter, pagination server (`Hal. X / Y`, `Total N data`, tombol `Sebelumnya`/`Berikutnya`) yang reset ke page 1 saat filter berubah.

---

## 5. Evaluasi Model (`ModelEvaluationScreen`)

- Mempertahankan seluruh informasi aktual dari `GET /api/classifications/evaluation`: status prototipe, warning metodologis, 5 fitur penelitian, `audit_data` database, serta catatan metodologis.
- Membedakan secara eksplisit antara **Distribusi Kelas Data Latih (Training / In-Sample — 125 Sampel)** dengan **Evaluasi Pengujian Independen (Holdout)**.
- Ketika `evaluation == null`, layar menampilkan keterangan tegas bahwa evaluasi pengujian independen/holdout (`Accuracy`, `Precision`, `Recall`, `F1-Score`, `Confusion Matrix`) **belum tersedia** dan tidak menghitung atau mengarang metrik palsu.
- Ketika `evaluation != null` di masa mendatang, helper `_buildEvaluationMetricWidgets()` merender seluruh metrik dari JSON backend secara terstruktur.
- Dilengkapi penjagaan RBAC opsional melalui parameter `user` (Admin & HR diizinkan; Karyawan ditolak).

---

## 6. Daftar File Baru & File yang Diubah

### File Baru
- `lib/models/report_model.dart` — Model `AttendanceReportSummaryModel`, `AttendanceReportModel`, `ClassificationReportSummaryModel`, `ClassificationReportModel`, dan `ReportExportFile`.
- `lib/services/report_service.dart` — `ReportService` menggunakan `ApiClient` terpusat (`get` & `downloadBytes`), parser header `Content-Disposition`, dan `ReportService.saveExportedFile` via `FilePicker.saveFile`.
- `lib/screens/hr/hr_attendance_report_screen.dart` — Halaman Laporan Presensi Bulanan & Ekspor CSV/PDF HR (read-only untuk Admin, blokir Karyawan).
- `lib/screens/hr/hr_classification_report_screen.dart` — Halaman Laporan Klasifikasi Kedisiplinan & Ekspor CSV/PDF HR (read-only untuk Admin, blokir Karyawan).
- `test/tahap_6d4_test.dart` — Suite pengujian Tahap 6D.4 mencakup seluruh 15 poin pengujian wajib.
- `TAHAP_6D4_LAPORAN_KLASIFIKASI_HR.md` — Laporan implementasi Tahap 6D.4 ini.

### File Diubah
- `lib/models/attendance_summary_model.dart` — Memperkaya `EmployeeBriefModel.fromJson` untuk parsing `employee_code`, `department.nama_departemen`, `unit_kerja`, dan `position.nama_jabatan`.
- `lib/models/classification_model.dart` — Menambahkan `ClassificationPeriodValidator` (konstanta 5 fitur, 3 kelas valid, disclaimer prototipe, `isCompletedPeriod`, `validatePeriod`) & perbaikan braces lint.
- `lib/screens/classification_screen.dart` — Menambahkan filter `kelas_prediksi` di dialog filter, pagination server (`Sebelumnya`/`Berikutnya`), validasi periode selesai sebelum submit, serta penegasan disclaimer prototipe penelitian.
- `lib/screens/model_evaluation_screen.dart` — Menambahkan parameter opsional `user` (RBAC), membedakan label data latih in-sample vs evaluasi pengujian independen/holdout, serta renderer metrik terstruktur untuk `evaluation != null`.
- `lib/screens/hr/hr_screens.dart` — Mengekspor `hr_attendance_report_screen.dart` dan `hr_classification_report_screen.dart`.
- `lib/screens/shells/hr_shell.dart` — Injeksi opsional `ReportService` & `ReportFileSaver`, aktivasi penuh Tab Laporan (menghapus placeholder `Tahap 6D`), serta meneruskan `user` ke `ModelEvaluationScreen`.
- `lib/screens/shells/admin_shell.dart` — Injeksi opsional `ReportService` & `HrDirectoryService`, menambahkan akses Laporan Presensi & Laporan Klasifikasi mode read-only pada Tab Monitoring.
- `lib/main.dart` — Menyediakan `sharedReportService` di `AuthGate` untuk `HrShell` dan `AdminShell`.
- `lib/services/attendance_summary_service.dart` & `lib/services/classification_service.dart` — Penambahan braces lint pada `if (idDepartment != null)`.

---

## 7. Hasil Pengujian

| Perintah | Hasil | Keterangan |
| :--- | :--- | :--- |
| `dart format lib test` | **PASS** | `Formatted 66 files (0 changed)` |
| `flutter analyze` | **PASS** | `No issues found! (ran in 4.5s)` |
| `flutter test` | **PASS** | **87 / 87 All tests passed!** (seluruh 80 test sebelumnya + 7 test baru Tahap 6D.4 mencakup 15 poin pengujian) |

---

## 8. Kendala & Catatan E2E yang Belum Dijalankan

### Kendala yang Ditemukan & Diselesaikan Selama Implementasi
1. **Perubahan API `file_picker: ^13.6.3`**: `FilePicker.platform.saveFile` tidak tersedia pada v13; method yang benar adalah `FilePicker.saveFile(...)` yang mengembalikan `Future<Uri?>` tanpa parameter `type`/`allowedExtensions` yang sudah deprecated.
2. **Tipe kembalian `HrDirectoryService`**: `fetchDepartments()` dan `fetchEmployees()` mengembalikan `DirectoryListResult<T>` (`.isSuccess`, `.items`), bukan `List<T>` langsung — telah disesuaikan pada kedua layar laporan HR.
3. **Kompatibilitas test lama `widget_test.dart`**: Penempatan filter kelas di dalam dialog filter `ClassificationScreen` menjaga teks badge `'Disiplin'` tetap unik pada kartu sehingga seluruh 80 test regresi lama lulus tanpa modifikasi.

### Catatan Pengujian E2E (Belum Dijalankan)
- Seluruh 87 test otomatis dijalankan menggunakan `MockClient` dan callback mock `fileSaver`, **bukan** terhadap server Laravel aktif.
- Pengujian End-to-End (E2E) langsung terhadap server Laravel (`http://192.168.1.157:8000/api`) dan perangkat Android fisik/emulator yang perlu dilakukan saat uji integrasi perangkat:
  1. Login akun HR -> buka Tab Laporan -> verifikasi angka ringkasan Laporan Presensi & Laporan Klasifikasi terhadap database `presensi_prj`.
  2. Uji unduh & simpan file nyata **Ekspor CSV** dan **Ekspor PDF** pada perangkat Android (cek hasil file di File Manager / pembaca PDF / Excel UTF-8 BOM).
  3. Uji eksekusi klasifikasi periode selesai vs periode berjalan (`422`), serta kasus summary dengan fitur `NULL` (`missing_features`).
  4. Login akun Admin -> pastikan laporan & evaluasi tampil read-only tanpa tombol Ekspor/Classify dan backend mengembalikan `403` untuk endpoint khusus HR.
