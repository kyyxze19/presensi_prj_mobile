/// Validator input form Karyawan sesuai aturan `EmployeeController.php`.
class EmployeeValidator {
  const EmployeeValidator._();

  static const int maxCodeLength = 30;
  static const int maxNameLength = 100;
  static const int maxPhoneLength = 20;
  static const int maxUnitKerjaLength = 100;
  static const List<String> validGenders = ['L', 'P'];
  static const List<String> validStatuses = ['Aktif', 'Tidak Aktif'];

  static String? validateEmployeeCode(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Kode karyawan wajib diisi.';
    }
    if (trimmed.length > maxCodeLength) {
      return 'Kode karyawan maksimal $maxCodeLength karakter.';
    }
    return null;
  }

  static String? validateNamaKaryawan(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Nama karyawan wajib diisi.';
    }
    if (trimmed.length > maxNameLength) {
      return 'Nama karyawan maksimal $maxNameLength karakter.';
    }
    return null;
  }

  static String? validateJenisKelamin(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (!validGenders.contains(trimmed)) {
      return 'Jenis kelamin harus L atau P.';
    }
    return null;
  }

  static String? validateNoTelepon(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length > maxPhoneLength) {
      return 'Nomor telepon maksimal $maxPhoneLength karakter.';
    }
    return null;
  }

  static String? validateUnitKerja(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length > maxUnitKerjaLength) {
      return 'Unit kerja maksimal $maxUnitKerjaLength karakter.';
    }
    return null;
  }

  static String? validateTanggalMasuk(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final regex = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    if (!regex.hasMatch(trimmed) || DateTime.tryParse(trimmed) == null) {
      return 'Format tanggal masuk harus YYYY-MM-DD.';
    }
    return null;
  }

  static String? validateStatus(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!validStatuses.contains(trimmed)) {
      return 'Status karyawan harus Aktif atau Tidak Aktif.';
    }
    return null;
  }
}

/// Ringkasan akun pengguna yang tertaut pada detail karyawan (`GET /api/employees/{id}`).
class EmployeeLinkedUserModel {
  final int idUser;
  final int? idEmployee;
  final String username;
  final String role;
  final String statusUser;

  const EmployeeLinkedUserModel({
    required this.idUser,
    this.idEmployee,
    required this.username,
    required this.role,
    required this.statusUser,
  });

  factory EmployeeLinkedUserModel.fromJson(Map<String, dynamic> json) {
    int? parseNullableInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    return EmployeeLinkedUserModel(
      idUser: parseNullableInt(json['id_user'] ?? json['id']) ?? 0,
      idEmployee: parseNullableInt(json['id_employee']),
      username: json['username']?.toString().trim() ?? '-',
      role: json['role']?.toString().trim() ?? '-',
      statusUser: json['status_user']?.toString().trim() ?? 'Aktif',
    );
  }
}

/// Model data Karyawan dari backend Laravel (`GET /api/employees` & detail).
class EmployeeModel {
  final int idEmployee;
  final String? employeeCode;
  final String namaKaryawan;
  final String? jenisKelamin;
  final String? alamat;
  final String? unitKerja;
  final int? idDepartment;
  final String? departmentName;
  final int? idPosition;
  final String? positionName;
  final String? tanggalMasuk;
  final String? statusKaryawan;
  final String? noTelepon;
  final EmployeeLinkedUserModel? linkedUser;

  const EmployeeModel({
    required this.idEmployee,
    this.employeeCode,
    required this.namaKaryawan,
    this.jenisKelamin,
    this.alamat,
    this.unitKerja,
    this.idDepartment,
    this.departmentName,
    this.idPosition,
    this.positionName,
    this.tanggalMasuk,
    this.statusKaryawan,
    this.noTelepon,
    this.linkedUser,
  });

  bool get isActive =>
      (statusKaryawan ?? 'Aktif').trim().toLowerCase() == 'aktif';

  String get jenisKelaminLabel {
    final g = jenisKelamin?.trim().toUpperCase();
    if (g == 'L') return 'Laki-laki';
    if (g == 'P') return 'Perempuan';
    return '-';
  }

  factory EmployeeModel.fromJson(Map<String, dynamic> json) {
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

    String? normalizeDateOnly(dynamic v) {
      final raw = nonEmpty(v);
      if (raw == null) return null;
      if (raw.length >= 10) {
        return raw.substring(0, 10);
      }
      return raw;
    }

    final dept = json['department'] is Map<String, dynamic>
        ? json['department'] as Map<String, dynamic>
        : null;
    final pos = json['position'] is Map<String, dynamic>
        ? json['position'] as Map<String, dynamic>
        : null;
    final rawUser = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : null;

    return EmployeeModel(
      idEmployee: parseNullableInt(json['id_employee'] ?? json['id']) ?? 0,
      employeeCode: nonEmpty(json['employee_code']),
      namaKaryawan: nonEmpty(json['nama_karyawan']) ?? 'Karyawan',
      jenisKelamin: nonEmpty(json['jenis_kelamin']),
      alamat: nonEmpty(json['alamat']),
      unitKerja: nonEmpty(json['unit_kerja']),
      idDepartment: parseNullableInt(json['id_department']),
      departmentName:
          nonEmpty(dept?['nama_departemen']) ?? nonEmpty(json['unit_kerja']),
      idPosition: parseNullableInt(json['id_position']),
      positionName: nonEmpty(pos?['nama_jabatan']),
      tanggalMasuk: normalizeDateOnly(json['tanggal_masuk']),
      statusKaryawan: nonEmpty(json['status_karyawan']),
      noTelepon: nonEmpty(json['no_telepon']),
      linkedUser: rawUser != null
          ? EmployeeLinkedUserModel.fromJson(rawUser)
          : null,
    );
  }

  String get displayLabel =>
      employeeCode != null ? '$namaKaryawan ($employeeCode)' : namaKaryawan;
}
