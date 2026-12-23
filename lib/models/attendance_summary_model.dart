/// Helper parsing angka nullable agar nilai `null` dari backend
/// TIDAK pernah dikonversi diam-diam menjadi `0`.
int? parseNullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed) ?? double.tryParse(trimmed)?.toInt();
  }
  return null;
}

double? parseNullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed);
  }
  return null;
}

/// Ringkasan informasi karyawan yang disertakan pada relasi summary / klasifikasi / laporan
class EmployeeBriefModel {
  final int idEmployee;
  final String? namaKaryawan;
  final String? employeeCode;
  final String? nip;
  final String? jabatan;
  final String? departemen;

  const EmployeeBriefModel({
    required this.idEmployee,
    this.namaKaryawan,
    this.employeeCode,
    this.nip,
    this.jabatan,
    this.departemen,
  });

  factory EmployeeBriefModel.fromJson(Map<String, dynamic> json) {
    String? deptName;
    final rawDept = json['department'];
    if (rawDept is Map<String, dynamic>) {
      deptName = rawDept['nama_departemen']?.toString();
    }
    deptName ??= (json['departemen'] ?? json['unit_kerja'] ?? json['divisi'])
        ?.toString();

    String? posName;
    final rawPos = json['position'];
    if (rawPos is Map<String, dynamic>) {
      posName = rawPos['nama_jabatan']?.toString();
    }
    posName ??= json['jabatan']?.toString();

    final code = json['employee_code']?.toString();

    return EmployeeBriefModel(
      idEmployee: parseNullableInt(json['id_employee'] ?? json['id']) ?? 0,
      namaKaryawan:
          (json['nama_karyawan'] ??
                  json['nama_lengkap'] ??
                  json['nama'] ??
                  json['name'])
              ?.toString(),
      employeeCode: (code != null && code.trim().isNotEmpty)
          ? code.trim()
          : null,
      nip: (json['nip'] ?? json['nik'] ?? code)?.toString(),
      jabatan: (posName != null && posName.trim().isNotEmpty)
          ? posName.trim()
          : null,
      departemen: (deptName != null && deptName.trim().isNotEmpty)
          ? deptName.trim()
          : null,
    );
  }

  String get displayName {
    if (namaKaryawan != null && namaKaryawan!.trim().isNotEmpty) {
      return namaKaryawan!.trim();
    }
    return 'Karyawan #$idEmployee';
  }
}

/// Model Rekapitulasi Presensi Bulanan (GET /api/attendance-summaries)
///
/// Sesuai kontrak integrasi Gaussian Naive Bayes (prototype-1.0):
/// - `jumlahKehadiran`, `jumlahIzin`, `jumlahSakit`, `hariKerjaTerverifikasi`,
///   dan `persentaseKehadiran` bersifat nullable (`int?` / `double?`).
/// - Nilai `null` HARUS tetap dipertahankan sebagai `null` (tidak diubah ke `0`).
class AttendanceSummaryModel {
  final int idSummary;
  final int idEmployee;
  final String? periode;
  final int? bulan;
  final int? tahun;
  final String? tanggalMulai;
  final String? tanggalSelesai;

  // 5 Fitur Gaussian Naive Bayes (semua nullable sesuai skema backend)
  final int? jumlahKehadiran;
  final int? jumlahIzin;
  final int? jumlahSakit;
  final int? hariKerjaTerverifikasi;
  final double? persentaseKehadiran;

  // Field pendukung opsional dari backend (sesuai tabel attendance_summaries Laravel)
  final int? jumlahKeterlambatan;
  final int? jumlahAlpha;
  final double? durasiJamKerja;
  final double? totalJamLembur;
  final String? kelasAktual;
  final EmployeeBriefModel? employee;

  const AttendanceSummaryModel({
    required this.idSummary,
    required this.idEmployee,
    this.periode,
    this.bulan,
    this.tahun,
    this.tanggalMulai,
    this.tanggalSelesai,
    this.jumlahKehadiran,
    this.jumlahIzin,
    this.jumlahSakit,
    this.hariKerjaTerverifikasi,
    this.persentaseKehadiran,
    this.jumlahKeterlambatan,
    this.jumlahAlpha,
    this.durasiJamKerja,
    this.totalJamLembur,
    this.kelasAktual,
    this.employee,
  });

  factory AttendanceSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawTanggalMulai = json['tanggal_mulai']?.toString();
    final rawTanggalSelesai = json['tanggal_selesai']?.toString();

    int? parsedBulan = parseNullableInt(json['bulan']);
    int? parsedTahun = parseNullableInt(json['tahun']);
    String? rawPeriode = json['periode']?.toString();

    // Backend Laravel menyimpan tanggal_mulai (YYYY-MM-DD) tanpa kolom periode/bulan/tahun terpisah
    if ((rawPeriode == null || rawPeriode.trim().isEmpty) &&
        rawTanggalMulai != null &&
        rawTanggalMulai.length >= 7) {
      final dt = DateTime.tryParse(rawTanggalMulai);
      if (dt != null) {
        parsedTahun ??= dt.year;
        parsedBulan ??= dt.month;
        rawPeriode = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
      }
    }

    if ((rawPeriode == null || rawPeriode.trim().isEmpty) &&
        parsedTahun != null &&
        parsedBulan != null) {
      rawPeriode = '$parsedTahun-${parsedBulan.toString().padLeft(2, '0')}';
    }

    return AttendanceSummaryModel(
      idSummary: parseNullableInt(json['id_summary'] ?? json['id']) ?? 0,
      idEmployee: parseNullableInt(json['id_employee']) ?? 0,
      periode: rawPeriode,
      bulan: parsedBulan,
      tahun: parsedTahun,
      tanggalMulai: rawTanggalMulai,
      tanggalSelesai: rawTanggalSelesai,
      jumlahKehadiran: parseNullableInt(json['jumlah_kehadiran']),
      jumlahIzin: parseNullableInt(json['jumlah_izin']),
      jumlahSakit: parseNullableInt(json['jumlah_sakit']),
      hariKerjaTerverifikasi: parseNullableInt(
        json['hari_kerja_terverifikasi'],
      ),
      persentaseKehadiran: parseNullableDouble(json['persentase_kehadiran']),
      jumlahKeterlambatan: parseNullableInt(
        json['jumlah_keterlambatan'] ?? json['jumlah_terlambat'],
      ),
      jumlahAlpha: parseNullableInt(json['jumlah_alpha']),
      durasiJamKerja: parseNullableDouble(
        json['durasi_jam_kerja'] ?? json['total_jam_kerja'],
      ),
      totalJamLembur: parseNullableDouble(json['total_jam_lembur']),
      kelasAktual:
          (json['kelas_aktual'] ??
                  json['label_kedisiplinan'] ??
                  json['label_aktual'] ??
                  json['label'])
              ?.toString(),
      employee: json['employee'] is Map<String, dynamic>
          ? EmployeeBriefModel.fromJson(
              json['employee'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  /// Menampilkan periode terformat (`YYYY-MM` atau `-`)
  String get displayPeriode {
    if (periode != null && periode!.trim().isNotEmpty) {
      return periode!.trim();
    }
    if (tahun != null && bulan != null) {
      return '$tahun-${bulan.toString().padLeft(2, '0')}';
    }
    return '-';
  }

  String get employeeDisplayName =>
      employee?.displayName ?? 'Karyawan #$idEmployee';

  /// Format tampilan field int nullable: tampilkan `-` jika null (jangan ubah ke 0).
  static String formatNullableInt(int? value) {
    return value == null ? '-' : value.toString();
  }

  /// Format tampilan persentase kehadiran: tampilkan `-` jika null.
  String get formattedPersentaseKehadiran {
    if (persentaseKehadiran == null) return '-';
    final v = persentaseKehadiran!;
    if (v == v.roundToDouble()) {
      return '${v.toInt()}%';
    }
    return '${v.toStringAsFixed(2)}%';
  }

  /// Mengecek apakah terdapat fitur yang masih bernilai null
  List<String> get missingNullFeatures {
    final missing = <String>[];
    if (jumlahKehadiran == null) missing.add('jumlah_kehadiran');
    if (jumlahIzin == null) missing.add('jumlah_izin');
    if (jumlahSakit == null) missing.add('jumlah_sakit');
    if (hariKerjaTerverifikasi == null) missing.add('hari_kerja_terverifikasi');
    if (persentaseKehadiran == null) missing.add('persentase_kehadiran');
    return missing;
  }

  bool get hasIncompleteFeatures => missingNullFeatures.isNotEmpty;
}
