/// Validator input form Jabatan sesuai aturan `PositionController.php`.
class PositionValidator {
  const PositionValidator._();

  static const int maxCodeLength = 30;
  static const int maxNameLength = 100;
  static const int maxLevelLength = 50;
  static const List<String> validStatuses = ['Aktif', 'Tidak Aktif'];

  static String? validateKode(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Kode jabatan wajib diisi.';
    }
    if (trimmed.length > maxCodeLength) {
      return 'Kode jabatan maksimal $maxCodeLength karakter.';
    }
    return null;
  }

  static String? validateNama(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Nama jabatan wajib diisi.';
    }
    if (trimmed.length > maxNameLength) {
      return 'Nama jabatan maksimal $maxNameLength karakter.';
    }
    return null;
  }

  static String? validateLevel(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length > maxLevelLength) {
      return 'Level jabatan maksimal $maxLevelLength karakter.';
    }
    return null;
  }

  static String? validateStatus(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!validStatuses.contains(trimmed)) {
      return 'Status jabatan harus Aktif atau Tidak Aktif.';
    }
    return null;
  }
}

/// Model data Jabatan dari backend Laravel (`GET /api/positions`).
class PositionModel {
  final int idPosition;
  final String? kodeJabatan;
  final String namaJabatan;
  final String? levelJabatan;
  final String? deskripsi;
  final String statusJabatan;
  final int? employeesCount;

  const PositionModel({
    required this.idPosition,
    this.kodeJabatan,
    required this.namaJabatan,
    this.levelJabatan,
    this.deskripsi,
    required this.statusJabatan,
    this.employeesCount,
  });

  bool get isActive => statusJabatan.trim().toLowerCase() == 'aktif';

  factory PositionModel.fromJson(Map<String, dynamic> json) {
    int? parseNullableInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    String? nonEmpty(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    return PositionModel(
      idPosition: parseNullableInt(json['id_position'] ?? json['id']) ?? 0,
      kodeJabatan: nonEmpty(json['kode_jabatan']),
      namaJabatan: nonEmpty(json['nama_jabatan']) ?? 'Jabatan',
      levelJabatan: nonEmpty(json['level_jabatan']),
      deskripsi: nonEmpty(json['deskripsi']),
      statusJabatan: nonEmpty(json['status_jabatan']) ?? 'Aktif',
      employeesCount: parseNullableInt(json['employees_count']),
    );
  }
}
