# TAHAP 6F.2.1 — LIVE API CONNECTION & AUTHENTICATION TESTING

- **Proyek**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)
- **Backend Acuan**: `C:\NewLaragon\laragonFresh\www\presensi-prj-api` (READ-ONLY / tidak diubah)
- **Database**: MySQL `presensi_prj` (READ-ONLY / tidak diubah)
- **Tanggal Pengujian**: 23 Desember 2026
- **Metode**: Pengujian HTTP langsung (real `http.Client()` Flutter + live HTTP probe, **tanpa `MockClient`**).
- **Status Fase**: **PARTIAL PASS / BLOCKED** (Koneksi server, MySQL, Base URL, & skenario error live **PASS**; login terautentikasi ketiga role & revoke token live **BLOCKED** karena password asli akun tidak tersedia dan belum ada akun `role = 'hr'` di database).

---

## 1. Base URL Aktual

- **IPv4 Wi-Fi PC aktif**: `192.168.1.157`
- **Base URL aktual yang diuji**: `http://192.168.1.157:8000/api`
- **Kesesuaian dengan Flutter**: Cocok 100% dengan `ApiConfig.defaultBaseUrl` (`http://192.168.1.157:8000/api`) pada `lib/core/config/api_config.dart`.
- **Verifikasi Loopback**: `http://127.0.0.1:8000/api` juga aktif dan merespons (untuk skenario kabel USB `adb reverse tcp:8000 tcp:8000`).

---

## 2. Status Server Laravel & Database MySQL

| Komponen | Status | Bukti Aktual |
| --- | --- | --- |
| Laravel HTTP Server | **PASS (RUNNING)** | `php.exe` (PID `10708`) listening pada `0.0.0.0:8000` |
| MySQL Server | **PASS (RUNNING)** | `mysqld.exe` (PID `39592`) listening pada port `3306` |
| Koneksi Laravel → MySQL | **PASS (CONNECTED)** | `DB_DATABASE=presensi_prj`, `MYSQL_CONNECTED=YES` |
| Daftar Akun Eksisting (`presensi_prj.users`) | **DATA TERBATAS** | Hanya terdapat **2 akun**: `id_user=1` (`username: admin`, `role: admin`, `status_user: Aktif`, `id_employee: null`) dan `id_user=2` (`username: karyawan_test`, `role: karyawan`, `status_user: Aktif`, `id_employee: 1`). **Belum ada akun `role: hr`** dan **belum ada akun `status_user: Tidak Aktif`**. |

*Catatan kepatuhan aturan: Tidak menjalankan migration, seeder, truncate, pembuatan akun baru, maupun tebak-menebak password.*

---

## 3. Hasil Pengujian Setiap Endpoint (Live HTTP & Flutter `ApiClient`/`AuthService`)

| No | Endpoint & Skenario | HTTP Aktual | Respons Aktual / Perilaku Flutter | Status |
| --- | --- | --- | --- | --- |
| 1 | `GET /api/user` (tanpa token) | `401` | `{"message":"Unauthenticated."}` | **PASS** |
| 2 | `GET /api/profile` (tanpa token) | `401` | `{"message":"Unauthenticated."}` (terverifikasi via live probe & Flutter `ApiClient`) | **PASS** |
| 3 | `POST /api/logout` (tanpa token) | `401` | `{"message":"Unauthenticated."}` (terverifikasi via live probe & Flutter `ApiClient`) | **PASS** |
| 4 | `GET /api/user` & `GET /api/profile` (Bearer token tidak valid) | `401` | `{"message":"Unauthenticated."}`; Flutter `AuthController.initialize()` otomatis masuk `AuthStatus.unauthenticated` dan menghapus token lokal tidak valid | **PASS** |
| 5 | `POST /api/login` (password salah untuk `admin`) | `422` | `{"message":"Username atau password salah.","errors":{"username":["Username atau password salah."]}}`; Flutter `AuthService.login()` mengembalikan `ApiErrorType.validation`, tidak menyimpan token | **PASS** |
| 6 | `POST /api/login` (payload kosong `{}`) | `422` | Validasi Laravel mengembalikan error field `username` & `password` wajib diisi | **PASS** |
| 7 | `POST /api/login` (kredensial valid) | — | Belum dapat dieksekusi karena password plain-text akun `admin` & `karyawan_test` tidak tersedia di repo/seeder | **BLOCKED** |
| 8 | `GET /api/user` (token valid) | — | Menunggu token live dari login valid | **BLOCKED** |
| 9 | `GET /api/profile` (token valid) | — | Menunggu token live dari login valid | **BLOCKED** |
| 10 | `POST /api/logout` (revoke token valid di server) | — | Menunggu token live dari login valid | **BLOCKED** |

---

## 4. Hasil Pengujian Login Tiga Role & Routing Shell

| Role | Akun di DB (`presensi_prj.users`) | Login Live | Token & Profil | Routing Shell | Logout & Revoke | Status |
| --- | --- | --- | --- | --- | --- | --- |
| **Admin** | `admin` (`id_user=1`, `Aktif`) | Belum diuji (password tidak tersedia; dilarang menebak) | — | Target: `AdminShell` | — | **BLOCKED** |
| **HR** | *Tidak ditemukan akun `role='hr'` di database* | Tidak dapat diuji (dilarang membuat akun baru) | — | Target: `HrShell` | — | **BLOCKED** |
| **Karyawan** | `karyawan_test` (`id_user=2`, `id_employee=1`, `Aktif`) | Belum diuji (password tidak tersedia; dilarang menebak) | — | Target: `KaryawanShell` | — | **BLOCKED** |

---

## 5. Hasil Pengujian Error, Token & Logout

- **Endpoint tanpa autentikasi**: **PASS** — `GET /api/user`, `GET /api/profile`, dan `POST /api/logout` seluruhnya menolak dengan HTTP `401` (`Unauthenticated.`).
- **Token tidak valid**: **PASS** — Request dengan `Authorization: Bearer invalid-live-token-6f21` ditolak HTTP `401` oleh Laravel live; Flutter `AuthController.initialize()` langsung membersihkan token lokal dan mengarahkan state ke `AuthStatus.unauthenticated`.
- **Password salah**: **PASS** — `POST /api/login` menolak dengan HTTP `422` (`Username atau password salah.`) dan `AuthService.login()` memetakan ke `ApiErrorType.validation` tanpa menyimpan token.
- **Pencabutan token pasca-logout (`POST /api/logout` dengan token valid)**: **BLOCKED** — Menunggu kredensial login yang valid untuk menguji penggunaan ulang token setelah logout.
- **Akun nonaktif (`status_user = 'Tidak Aktif'`)**: **BLOCKED** — Belum tersedia akun berstatus `Tidak Aktif` pada database `presensi_prj`.

---

## 6. Status Ringkas Fase 6F.2.1

- **Koneksi Server Laravel & MySQL**: **PASS**
- **Pengujian Error Autentikasi Live (401 & 422 via Flutter `ApiClient`/`AuthService`/`AuthController`)**: **PASS**
- **Login 3 Role, Profil Live, Routing Shell Live, & Token Revocation Pasca-Logout**: **BLOCKED**

---

## 7. Bug yang Ditemukan

- **Tidak ditemukan bug** pada Flutter (`ApiConfig`, `ApiClient`, `AuthService`, `AuthController`) maupun konektivitas endpoint autentikasi Laravel dari seluruh skenario live yang dapat dijalankan.
- **Tidak ada source code yang diubah** pada fase ini sesuai aturan.

---

## 8. Rekomendasi & Langkah untuk Membuka Blokir (Unblock)

Agar seluruh skenario **Tahap 6F.2.1** dapat diselesaikan hingga **100% PASS** secara live:
1. Informasikan password aktif untuk akun pengujian `admin` dan `karyawan_test` yang ada di database `presensi_prj`.
2. Siapkan (melalui panel/backend Anda) 1 akun pengujian dengan `role = 'hr'` (`status_user = 'Aktif'`) — dan secara opsional 1 akun `status_user = 'Tidak Aktif'` — agar pengujian login 3 role (`Admin`, `HR`, `Karyawan`), pembuktian sesi tidak tertukar antarrole, pencabutan token pasca-logout, serta pengujian akun nonaktif dapat dijalankan secara live tanpa `MockClient`.
