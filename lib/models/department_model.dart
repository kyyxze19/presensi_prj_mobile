/// Validator input form Departemen sesuai aturan `DepartmentController.php`.
class DepartmentValidator {
  const DepartmentValidator._();

  static const int maxCodeLength = 30;
  static const int maxNameLength = 100;
  static const List<String> validStatuses = ['Aktif', 'Tidak Aktif'];

  static String? validateKode(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Kode departemen wajib diisi.';
    }
    if (trimmed.length > maxCodeLength) {
      return 'Kode departemen maksimal $maxCodeLength karakter.';
    }
    return null;
  }

  static String? validateNama(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Nama departemen wajib diisi.';
    }
    if (trimmed.length > maxNameLength) {
      return 'Nama departemen maksimal $maxNameLength karakter.';
    }
    return null;
  }

  static String? validateStatus(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!validStatuses.contains(trimmed)) {
      return 'Status departemen harus Aktif atau Tidak Aktif.';
    }
    return null;
  }
}

/// Model data Departemen / Unit Kerja dari backend Laravel (`GET /api/departments`).
class DepartmentModel {
  final int idDepartment;
  final String? kodeDepartemen;
  final String namaDepartemen;
  final String? deskripsi;
  final String statusDepartemen;
  final int? employeesCount;

  const DepartmentModel({
    required this.idDepartment,
    this.kodeDepartemen,
    required this.namaDepartemen,
    this.deskripsi,
    required this.statusDepartemen,
    this.employeesCount,
  });

  bool get isActive => statusDepartemen.trim().toLowerCase() == 'aktif';

  factory DepartmentModel.fromJson(Map<String, dynamic> json) {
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

    return DepartmentModel(
      idDepartment: parseNullableInt(json['id_department'] ?? json['id']) ?? 0,
      kodeDepartemen: nonEmpty(json['kode_departemen']),
      namaDepartemen: nonEmpty(json['nama_departemen']) ?? 'Departemen',
      deskripsi: nonEmpty(json['deskripsi']),
      statusDepartemen: nonEmpty(json['status_departemen']) ?? 'Aktif',
      employeesCount: parseNullableInt(json['employees_count']),
    );
  }
}
