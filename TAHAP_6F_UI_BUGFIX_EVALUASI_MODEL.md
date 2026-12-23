# TAHAP 6F — UI BUGFIX HALAMAN EVALUASI MODEL

**Project**: Sistem Presensi Karyawan PT Prima Rama Jaya (`presensi_prj_mobile`)  
**Halaman Terdampak**: `ModelEvaluationScreen` (`lib/screens/model_evaluation_screen.dart`) & komponen global `EnterprisePillBadge` (`lib/widgets/enterprise_components.dart`)  
**Tanggal**: 23 Desember 2026  
**Status**: **SELESAI & TERVERIFIKASI** (`dart format` PASS · `flutter analyze` 0 issues · `flutter test` 150/150 PASS · Emulator 426dp, 360dp, & 320dp PASS tanpa overflow)

---

## 1. Penyebab Akar Masalah (Root Cause)

Berdasarkan inspeksi widget pada kartu **Status Model Evaluasi** (`lib/screens/model_evaluation_screen.dart`) dan komponen `EnterprisePillBadge` (`lib/widgets/enterprise_components.dart`):

1. **Badge Status Panjang diletakkan satu `Row` dengan Judul Tanpa Wrapping**:
   - Sebelumnya, `Row` pada kartu `Status Model Evaluasi` memuat `[IconContainer, Expanded(Text('Status Model Evaluasi')), EnterprisePillBadge(label: data.status)]`.
   - Pada respons live backend Laravel, `data.status` bernilai panjang (contoh: `"PROTOTIPE - EVALUASI HOLDOUT BELUM TERSEDIA"`), bukan string pendek `"PROTOTIPE"`.
   - Karena `EnterprisePillBadge` tidak dibungkus `Flexible` dan teks di dalam `Row(mainAxisSize: MainAxisSize.min)` tidak memiliki `Flexible`/`softWrap`, badge menuntut lebar horizontal sangat besar.
   - Dampaknya:
     - Area `Expanded` untuk judul `"Status Model Evaluasi"` terkompresi ekstrem hingga selebar ~1 karakter sehingga judul tampil **vertikal satu huruf per baris**.
     - Sisa lebar badge tetap melebihi batas kanan kartu dan menimbulkan **`RenderFlex overflowed by 9.4 pixels on the right`**.

2. **Potensi Penyempitan Tambahan pada Layar Kecil (`320dp–360dp`)**:
   - `EnterprisePillBadge` sebelumnya merender `Text(label)` langsung di dalam `Row(mainAxisSize: MainAxisSize.min)` tanpa `Flexible`, sehingga label panjang pada layar sempit berisiko memicu overflow.
   - `_buildInfoRow` dan `_buildTrainingDistributionRows` pada `ModelEvaluationScreen` memiliki `Text(label)` tanpa `Flexible`/`Expanded` yang berpotensi menyempitkan baris pada layar sangat kecil.

---

## 2. File yang Diubah (Frontend Flutter ONLY)

1. `lib/screens/model_evaluation_screen.dart`
2. `lib/widgets/enterprise_components.dart`
3. `test/widget_test.dart` (penambahan regression widget test layar `320×640`, `360×740`, dan `412×915`)

> **Konfirmasi Batasan**: Tidak ada perubahan pada backend Laravel, database MySQL, endpoint API, perhitungan Gaussian Naïve Bayes (`prototype-1.0`, 5 fitur), data evaluasi, maupun teks peringatan metodologis prototipe.

---

## 3. Solusi yang Diterapkan

1. **Restrukturisasi Kartu Status Model Evaluasi (`lib/screens/model_evaluation_screen.dart`)**:
   - Baris header kartu kini khusus berisi `[IconContainer, SizedBox(10), Expanded(Text('Status Model Evaluasi'))]` sehingga judul selalu mendapat ruang horizontal penuh dan tampil normal secara horizontal.
   - Badge status prototipe (`data.status`) dipindahkan ke baris tersendiri tepat di bawah judul (`SizedBox(height: 10)`) dengan ikon info dan gaya Modern Enterprise Clean (`AppColors.warningSoft`, `AppColors.warningBorder`, `AppColors.warningDark`, sudut `AppRadius.sm`), sehingga tetap menonjolkan status prototipe tanpa pernah mendesak judul atau keluar batas kartu.
   - Baris metadata `_buildInfoRow` (`Flexible(flex: 2)` untuk label + `Expanded(flex: 3)` untuk nilai) dan `_buildTrainingDistributionRows` (`Expanded` untuk nama kelas) diperkuat agar responsif pada layar sempit (`320dp`).

2. **Proteksi Wrapping Global pada `EnterprisePillBadge` (`lib/widgets/enterprise_components.dart`)**:
   - Membungkus `Text(label, softWrap: true)` dengan `Flexible` di dalam `Row(mainAxisSize: MainAxisSize.min)` serta menambahkan parameter opsional `borderRadius` sehingga badge otomatis melakukan line-wrapping rapi ketika menerima label panjang di layar mana pun.

---

## 4. Hasil Pengujian & Verifikasi

### A. Automated Checks
| Pemeriksaan | Perintah | Hasil Aktual |
|---|---|---|
| Format Kode | `dart format --output=none --set-exit-if-changed lib test` | **PASS** (`108 files, 0 changed`) |
| Static Analysis | `flutter analyze` | **PASS** (`No issues found!`) |
| Unit & Widget Tests | `flutter test` | **PASS** (`150/150 All tests passed!`, termasuk regression test baru untuk `320×640`, `360×740`, & `412×915` dengan status `"PROTOTIPE - EVALUASI HOLDOUT BELUM TERSEDIA"`) |

### B. Verifikasi Visual pada Android Emulator (`Pixel 9 Pro API 35`)
Diperiksa langsung melalui screenshot aktual dengan string status panjang `"PROTOTIPE - EVALUASI HOLDOUT BELUM TERSEDIA"`:

| Ukuran Layar Emulator | Screenshot Aktual | Hasil Visual |
|---|---|---|
| **Normal** (`1280×2856 @ 480dpi` / `426×952dp`) | `vqa_screenshots/eval_fix_normal.png` | **PASS** — Judul horizontal normal, badge 1 baris utuh di dalam kartu, 0 overflow. |
| **Kecil** (`720×1280 @ 320dpi` / `360×640dp`) | `vqa_screenshots/eval_fix_small_360dp.png` | **PASS** — Judul horizontal normal, badge wrap 2 baris rapi di dalam kartu, 0 overflow. |
| **Sangat Kecil / Compact** (`640×1136 @ 320dpi` / `320×568dp`) | `vqa_screenshots/eval_fix_compact_320dp.png` | **PASS** — Judul tetap horizontal 1 baris, badge wrap 2 baris utuh di dalam kartu, 0 overflow. |

![Normal 426dp](vqa_screenshots/eval_fix_normal.png)
![Small 360dp](vqa_screenshots/eval_fix_small_360dp.png)
![Compact 320dp](vqa_screenshots/eval_fix_compact_320dp.png)
