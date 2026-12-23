import 'employee_model.dart';

/// Validator input form Akun Pengguna sesuai kontrak `UserController.php`.
class AdminUserValidator {
  const AdminUserValidator._();

  static const int maxUsernameLength = 50;
  static const int minPasswordLength = 6;
  static const List<String> validRoles = ['admin', 'hr', 'karyawan'];
  static const List<String> validStatuses = ['Aktif', 'Tidak Aktif'];

  static String? validateUsername(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Username wajib diisi.';
    }
    if (trimmed.length > maxUsernameLength) {
      return 'Username maksimal $maxUsernameLength karakter.';
    }
    return null;
  }

  static String? validatePassword(String? value, {required bool isRequired}) {
    final raw = value ?? '';
    if (raw.isEmpty) {
      return isRequired ? 'Password wajib diisi.' : null;
    }
    if (raw.length < minPasswordLength) {
      return 'Password minimal $minPasswordLength karakter.';
    }
    return null;
  }

  static String? validatePasswordConfirmation({
    required String password,
    required String? confirmation,
    required bool isRequired,
  }) {
    final confirm = confirmation ?? '';
    if (!isRequired && password.isEmpty && confirm.isEmpty) {
      return null;
    }
    if (confirm.isEmpty) {
      return 'Konfirmasi password wajib diisi.';
    }
    if (confirm != password) {
      return 'Konfirmasi password tidak cocok.';
    }
    return null;
  }

  static String? validateRole(String? value) {
    final trimmed = value?.trim().toLowerCase() ?? '';
    if (!validRoles.contains(trimmed)) {
      return 'Role harus admin, hr, atau karyawan.';
    }
    return null;
  }

  static String? validateStatus(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!validStatuses.contains(trimmed)) {
      return 'Status akun harus Aktif atau Tidak Aktif.';
    }
    return null;
  }

  static String? validateEmployeeForRole({
    required String role,
    required int? idEmployee,
  }) {
    if (role.trim().toLowerCase() == 'karyawan' && idEmployee == null) {
      return 'Akun dengan role karyawan wajib ditautkan dengan data karyawan.';
    }
    return null;
  }
}

/// Model akun pengguna khusus manajemen Admin (`GET /api/users` & `/api/users/{id}`).
///
/// Terpisah dari `UserModel` agar tidak memengaruhi `AuthController`, profil,
/// maupun seluruh role yang sudah berjalan. Tidak pernah menyimpan password.
class AdminUserModel {
  final int idUser;
  final String username;
  final String role;
  final String statusUser;
  final int? idEmployee;
  final EmployeeModel? employee;

  const AdminUserModel({
    required this.idUser,
    required this.username,
    required this.role,
    required this.statusUser,
    this.idEmployee,
    this.employee,
  });

  bool get isActive => statusUser.trim().toLowerCase() == 'aktif';

  String? get departmentName => employee?.departmentName;
  String? get positionName => employee?.positionName;

  String get roleLabel {
    switch (role.trim().toLowerCase()) {
      case 'admin':
        return 'Admin';
      case 'hr':
        return 'HR';
      case 'karyawan':
        return 'Karyawan';
      default:
        return role;
    }
  }

  String? get employeeDisplayLabel => employee?.displayLabel;

  factory AdminUserModel.fromJson(Map<String, dynamic> json) {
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

    final rawEmployee = json['employee'] is Map<String, dynamic>
        ? json['employee'] as Map<String, dynamic>
        : null;
    final parsedEmployee = rawEmployee != null
        ? EmployeeModel.fromJson(rawEmployee)
        : null;

    return AdminUserModel(
      idUser: parseNullableInt(json['id_user'] ?? json['id']) ?? 0,
      username: nonEmpty(json['username']) ?? '-',
      role: (nonEmpty(json['role']) ?? '').toLowerCase(),
      statusUser: nonEmpty(json['status_user']) ?? 'Aktif',
      idEmployee:
          parseNullableInt(json['id_employee']) ?? parsedEmployee?.idEmployee,
      employee: parsedEmployee,
    );
  }
}
