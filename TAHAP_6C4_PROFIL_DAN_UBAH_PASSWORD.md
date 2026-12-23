# LAPORAN TAHAP 6C.4 — IMPLEMENTASI PROFIL KARYAWAN DAN UBAH PASSWORD

**Project:** Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Fokus:** Frontend Flutter (Project Laravel dan database MySQL tidak dibuka maupun diubah)  
**Status Teknis Frontend:** Selesai pada level implementasi & pengujian otomatis (`flutter analyze` 0 issues, `62/62` Flutter tests lulus dengan `MockClient`; uji E2E langsung ke server Laravel & perangkat Android fisik belum dijalankan dalam sesi ini).

---

## 1. Hasil Audit Sebelum Implementasi

Audit terhadap kode Flutter aktual dan catatan kontrak backend dari Audit Tahap 6A menghasilkan temuan berikut:

1. **`UserModel` (`lib/models/user_model.dart`)**
   - Sudah mem-parsing `namaLengkap`, `employeeCode`, `departmentName`, `positionName`, dan `active_schedule`, namun belum memisahkan atau menampung field profil karyawan lainnya dari `GET /api/profile`: `nik`, `email`, `no_telepon`, `unit_kerja` (sebelumnya digabung fallback ke `departmentName`), dan `status_karyawan`.
2. **`AuthService` & `AuthController`**
   - `ApiConfig.updatePasswordUrl` (`PUT /api/profile/password`) sudah terdaftar, namun `AuthService` dan `AuthController` belum memiliki method `updatePassword()` / `changePassword()`.
   - Ditemukan celah minor pada konstruktor `AuthController`: ketika `apiClient` tidak dikirim secara eksplisit, `AuthService` sebelumnya membuat instance `ApiClient` terpisah sehingga callback `onUnauthorized` (`handleUnauthorized`) milik `AuthController` tidak otomatis terpanggil dari `AuthService`. Celah ini telah diperbaiki pada Tahap 6C.4 agar `AuthService` selalu memakai `_apiClient` bersama milik `AuthController`.
3. **`ProfilePanelView` & Integrasi Shell**
   - `ProfilePanelView` digunakan bersama oleh `AdminShell`, `HrShell`, dan `KaryawanShell`. Belum menampilkan kartu **Profil Karyawan** secara terstruktur dan belum memiliki tombol navigasi ke halaman **Ubah Password**.

---

## 2. Kontrak API yang Diverifikasi (dari Audit Tahap 6A)

### A. `GET /api/user` & `GET /api/profile`
- `GET /api/profile` mengembalikan:
```json
{
  "message": "Profil pengguna berhasil diambil.",
  "data": {
    "id_user": 5,
    "id_employee": 12,
    "username": "budi_karyawan",
    "role": "karyawan",
    "status_user": "Aktif",
    "employee": {
      "id_employee": 12,
      "nik": "3201011205980001",
      "employee_code": "PRJ-012",
      "nama_karyawan": "Budi Santoso",
      "email": "budi@primaramajaya.co.id",
      "no_telepon": "081234567890",
      "unit_kerja": "Operasional Lapangan",
      "status_karyawan": "Aktif",
      "department": { "id_department": 2, "nama_departemen": "Produksi" },
      "position": { "id_position": 4, "nama_jabatan": "Operator Senior" }
    },
    "active_schedule": {
      "nama_jadwal": "Jadwal Reguler",
      "jam_masuk": "08:00:00",
      "jam_pulang": "17:00:00",
      "toleransi_menit": 15
    }
  }
}
```

### B. `PUT /api/profile/password`
- **Akses:** Semua role aktif terautentikasi (`auth:sanctum`, `active.user`).
- **Request JSON (persis sesuai `AuthController@updatePassword` Laravel):**
```json
{
  "current_password": "passwordLama",
  "new_password": "passwordBaru123",
  "new_password_confirmation": "passwordBaru123"
}
```
- **Aturan validasi backend:**
  - `current_password`: `required`, `string`, diverifikasi terhadap `Hash::check`.
  - `new_password`: `required`, `string`, `min:6`, `confirmed` (`new_password_confirmation`).
- **Perilaku sesi token backend:**
  - Backend mencabut token perangkat lain (`where('id', '!=', $currentTokenId)->delete()`) dan **mempertahankan token sesi saat ini**.
  - Oleh karena itu, setelah `200 OK` (`{ "message": "Password berhasil diperbarui." }`), aplikasi Flutter **mempertahankan sesi login** dan tidak melakukan logout otomatis.
- **Penanganan error:** `401` (force logout via `AuthController.handleUnauthorized`), `403`, `422` (`message` + `errors`), `429`, `500+`, offline (`SocketException`), dan timeout (`TimeoutException`).

---

## 3. Fitur yang Dibuat

1. **Penyempurnaan Profil Karyawan (`UserModel` & `ProfilePanelView`)**
   - Menampilkan kartu **Profil Karyawan** (hanya muncul bila data kepegawaian tersedia dari API; tidak menampilkan field kosong maupun data dummy):
     - Nama Karyawan, NIK, Kode Karyawan, Email, Nomor Telepon, Departemen, Jabatan, Unit Kerja (ditampilkan bila berbeda dari Departemen atau Departemen kosong), Status Karyawan (badge), dan Jadwal Aktif.
   - Menampilkan kartu **Informasi Akun**: Username, ID Pengguna, ID Karyawan, Role, Status Akun (badge), dan Server API (tanpa mengekspos token/password).
   - Kompatibel penuh dengan `AdminShell`, `HrShell`, dan `KaryawanShell`.

2. **Halaman Ubah Password (`ChangePasswordScreen`)**
   - Input **Password Lama**, **Password Baru**, dan **Konfirmasi Password Baru**, masing-masing dilengkapi **visibility toggle** (tampilkan/sembunyikan password).
   - Menggunakan `AuthService.updatePassword()` melalui `ApiClient.put(ApiConfig.updatePasswordUrl, ...)` tanpa membuat service duplikat dan tanpa mencetak password ke log.
   - Setelah sukses: menampilkan banner & SnackBar sukses, membersihkan seluruh input password, mengembalikan toggle visibility ke tertutup, dan mempertahankan sesi login aktif.
   - Jika gagal: menampilkan banner error beserta rincian `fieldErrors` dari backend.

3. **Integrasi Navigasi 3 Role (`KaryawanShell`, `AdminShell`, `HrShell`, `AuthGate`)**
   - Tombol **Ubah Password** terhubung dari `ProfilePanelView` pada tab Profil `KaryawanShell` (serta tersedia juga di profil `AdminShell` & `HrShell` tanpa merusak perilaku lama).
   - Tombol **Segarkan Profil** (`GET /api/profile`) dan **Keluar dari Akun (Logout)** (`POST /api/logout`) tetap berfungsi penuh.

---

## 4. Validasi Password (`PasswordChangeValidator`)

| Field | Aturan Validasi | Pesan Error |
|---|---|---|
| `current_password` | Wajib diisi | `Password lama wajib diisi.` |
| `new_password` | Wajib diisi | `Password baru wajib diisi.` |
| `new_password` | Minimal 6 karakter (selaras aturan backend `min:6`) | `Password baru minimal 6 karakter.` |
| `new_password` | Berbeda dari password lama | `Password baru harus berbeda dari password lama.` |
| `new_password_confirmation` | Wajib diisi | `Konfirmasi password baru wajib diisi.` |
| `new_password_confirmation` | Sama persis dengan `new_password` | `Konfirmasi password tidak cocok dengan password baru.` |

---

## 5. Daftar File Baru dan Diubah

### File Baru
1. `lib/screens/auth/change_password_screen.dart` — Layar formulir Ubah Password lengkap dengan validasi, visibility toggle, loading, error/success banner.
2. `test/tahap_6c4_test.dart` — Suite pengujian otomatis mencakup seluruh 12 poin pengujian Bagian 6.
3. `TAHAP_6C4_PROFIL_DAN_UBAH_PASSWORD.md` — Laporan ini.

### File Diubah
1. `lib/models/user_model.dart` — Penambahan field nullable `nik`, `email`, `noTelepon`, `unitKerja`, `statusKaryawan`, helper `hasEmployeeProfileData`, serta pembaruan `fromJson` & `mergeProfile`.
2. `lib/services/auth_service.dart` — Penambahan `PasswordChangeValidator`, `ChangePasswordResult`, dan `updatePassword()` menggunakan `ApiClient`.
3. `lib/state/auth_controller.dart` — Penambahan `changePassword()`, perbaikan sharing `_apiClient` dengan `_authService` agar HTTP `401` memicu `handleUnauthorized`, dan return `Future<bool>` pada `refreshProfile()`.
4. `lib/widgets/profile_panel_view.dart` — Penyempurnaan tampilan Profil Karyawan + Informasi Akun + tombol `Ubah Password` (opsional, kompatibel Admin/HR/Karyawan).
5. `lib/screens/shells/karyawan_shell.dart` — Integrasi `authService` & navigasi `ChangePasswordScreen` di tab Profil.
6. `lib/screens/shells/admin_shell.dart` — Integrasi opsional `authService` & navigasi `ChangePasswordScreen` di tab Profil.
7. `lib/screens/shells/hr_shell.dart` — Integrasi opsional `authService` & navigasi `ChangePasswordScreen` di modal Profil.
8. `lib/main.dart` — Penerusan `authService: _controller.authService` ke `AdminShell`, `HrShell`, dan `KaryawanShell`.

---

## 6. Hasil Pengujian & Verifikasi Teknis

| Pemeriksaan | Perintah | Hasil |
|---|---|---|
| Formatting | `dart format` | **PASS** — seluruh file terformat rapi |
| Static Analysis | `flutter analyze` | **PASS** — `No issues found! (ran in 5.1s)` |
| Unit & Widget Tests | `flutter test` | **PASS** — **`62/62` tests passed** (31 test Tahap 6B & 6C.1 + 12 test Tahap 6C.2 + 10 test Tahap 6C.3 + 9 test suite Tahap 6C.4 mencakup seluruh 12 poin pengujian Bagian 6) |

### Cakupan 12 Poin Pengujian di `test/tahap_6c4_test.dart`
1. Parsing data profil lengkap (`UserModel.fromProfileResponse` & `mergeProfile`).
2. Tampilan data profil pada `ProfilePanelView` (data lengkap vs akun tanpa data karyawan tanpa dummy).
3. Validasi field password wajib diisi & berbeda dari password lama.
4. Validasi konfirmasi password harus cocok dengan password baru.
5. Validasi panjang password baru sesuai aturan backend (`min:6`).
6. Request `PUT /api/profile/password` dengan body `current_password`, `new_password`, `new_password_confirmation` & Bearer token.
7. Respons sukses `200 OK` (notifikasi tampil, input dibersihkan, token sesi tetap dipertahankan).
8. Respons HTTP `422` (parsing `message` & `fieldErrors` password lama tidak sesuai).
9. Respons HTTP `401` (memicu force logout pada `AuthController` dan menghapus token lokal).
10. Respons offline (`SocketException` -> `ApiErrorType.networkOffline`, token lokal tetap aman).
11. Navigasi dari tab Profil `KaryawanShell` ke `ChangePasswordScreen` + visibility toggle.
12. Logout dari `ProfilePanelView` tetap berjalan sebagaimana mestinya.

### Catatan Kejujuran Pengujian
- Seluruh pengujian pada tahap ini menggunakan `MockClient` pada Flutter test suite. **Pengujian integrasi E2E langsung ke server Laravel aktual (`PUT /api/profile/password` dan `GET /api/profile`) pada perangkat Android fisik belum dijalankan dalam sesi ini** dan tetap perlu diverifikasi pada saat QA langsung terhadap backend.

---

## 7. Masalah yang Belum Selesai & Tahap Selanjutnya

1. **Verifikasi E2E Perangkat Android Fisik + Server Laravel:** Perlu uji langsung perubahan password dan pemuatan field profil (`nik`, `email`, `no_telepon`, `unit_kerja`, `status_karyawan`) pada server Laravel aktif untuk memastikan seluruh nama kolom tabel `employees` terpetakan 100% sesuai payload produksi.
2. **Selesai Seluruh Modul Karyawan (Tahap 6C.1–6C.4):** Seluruh 4 sub-tahap Modul Karyawan telah selesai diimplementasikan dan lulus `62/62` tests.
3. **Tahap Berikutnya (`Tahap 6D`):** Implementasi Modul Operasional **HR** (Monitoring Presensi Harian seluruh karyawan, Verifikasi Izin & Sakit, Persetujuan Lembur, peningkatan Rekap/Klasifikasi dengan pemilihan karyawan, serta Laporan & Ekspor CSV/PDF).
