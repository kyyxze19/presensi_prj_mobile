/// Role eksplisit yang diakui sistem (TIDAK ada fallback `else = karyawan`).
enum AppRole { admin, hr, karyawan, unknown }

/// Model data User & profil ringkas dari backend Laravel (`GET /api/user` & `GET /api/profile`)
class UserModel {
  final int idUser;
  final int? idEmployee;
  final String username;
  final String role;
  final String? statusUser;

  // Field profil opsional yang diisi dari `GET /api/profile`
  final String? namaLengkap;
  final String? nik;
  final String? employeeCode;
  final String? email;
  final String? noTelepon;
  final String? departmentName;
  final String? positionName;
  final String? unitKerja;
  final String? statusKaryawan;
  final String? scheduleName;
  final String? jamMasuk;
  final String? jamPulang;
  final int? toleransiMenit;

  const UserModel({
    required this.idUser,
    this.idEmployee,
    required this.username,
    required this.role,
    this.statusUser,
    this.namaLengkap,
    this.nik,
    this.employeeCode,
    this.email,
    this.noTelepon,
    this.departmentName,
    this.positionName,
    this.unitKerja,
    this.statusKaryawan,
    this.scheduleName,
    this.jamMasuk,
    this.jamPulang,
    this.toleransiMenit,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    String? nonEmpty(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    final employee = json['employee'] is Map<String, dynamic>
        ? json['employee'] as Map<String, dynamic>
        : null;
    final department = employee?['department'] is Map<String, dynamic>
        ? employee!['department'] as Map<String, dynamic>
        : null;
    final position = employee?['position'] is Map<String, dynamic>
        ? employee!['position'] as Map<String, dynamic>
        : null;
    final schedule = json['active_schedule'] is Map<String, dynamic>
        ? json['active_schedule'] as Map<String, dynamic>
        : null;

    return UserModel(
      idUser: json['id_user'] is int
          ? json['id_user'] as int
          : int.tryParse(json['id_user']?.toString() ?? '0') ?? 0,
      idEmployee: json['id_employee'] != null
          ? (json['id_employee'] is int
                ? json['id_employee'] as int
                : int.tryParse(json['id_employee'].toString()))
          : null,
      username: (json['username'] as String?) ?? '',
      // PENTING: Jangan default ke 'karyawan' bila role kosong/tidak dikenal agar RBAC tetap aman.
      role: (json['role'] as String?)?.trim() ?? '',
      statusUser: nonEmpty(json['status_user']),
      namaLengkap: nonEmpty(employee?['nama_karyawan']),
      nik: nonEmpty(employee?['nik']),
      employeeCode: nonEmpty(employee?['employee_code']),
      email: nonEmpty(employee?['email'] ?? json['email']),
      noTelepon: nonEmpty(
        employee?['no_telepon'] ??
            employee?['no_hp'] ??
            employee?['telepon'] ??
            employee?['phone'],
      ),
      departmentName: nonEmpty(department?['nama_departemen']),
      positionName: nonEmpty(position?['nama_jabatan']),
      unitKerja: nonEmpty(employee?['unit_kerja']),
      statusKaryawan: nonEmpty(employee?['status_karyawan']),
      scheduleName: nonEmpty(schedule?['nama_jadwal']),
      jamMasuk: nonEmpty(schedule?['jam_masuk']),
      jamPulang: nonEmpty(schedule?['jam_pulang']),
      toleransiMenit: schedule?['toleransi_menit'] is int
          ? schedule!['toleransi_menit'] as int
          : int.tryParse(schedule?['toleransi_menit']?.toString() ?? ''),
    );
  }

  /// Parsing respons `GET /api/profile` (mendukung wrapper `data` maupun root JSON).
  factory UserModel.fromProfileResponse(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return UserModel.fromJson(data);
  }

  UserModel mergeProfile(UserModel profile) {
    return UserModel(
      idUser: profile.idUser != 0 ? profile.idUser : idUser,
      idEmployee: profile.idEmployee ?? idEmployee,
      username: profile.username.isNotEmpty ? profile.username : username,
      role: profile.role.isNotEmpty ? profile.role : role,
      statusUser: profile.statusUser ?? statusUser,
      namaLengkap: profile.namaLengkap ?? namaLengkap,
      nik: profile.nik ?? nik,
      employeeCode: profile.employeeCode ?? employeeCode,
      email: profile.email ?? email,
      noTelepon: profile.noTelepon ?? noTelepon,
      departmentName: profile.departmentName ?? departmentName,
      positionName: profile.positionName ?? positionName,
      unitKerja: profile.unitKerja ?? unitKerja,
      statusKaryawan: profile.statusKaryawan ?? statusKaryawan,
      scheduleName: profile.scheduleName ?? scheduleName,
      jamMasuk: profile.jamMasuk ?? jamMasuk,
      jamPulang: profile.jamPulang ?? jamPulang,
      toleransiMenit: profile.toleransiMenit ?? toleransiMenit,
    );
  }

  /// Menandakan apakah data kepegawaian tambahan tersedia dari `GET /api/profile`.
  bool get hasEmployeeProfileData =>
      namaLengkap != null ||
      nik != null ||
      employeeCode != null ||
      email != null ||
      noTelepon != null ||
      departmentName != null ||
      positionName != null ||
      unitKerja != null ||
      statusKaryawan != null ||
      scheduleName != null;

  Map<String, dynamic> toJson() {
    return {
      'id_user': idUser,
      'id_employee': idEmployee,
      'username': username,
      'role': role,
      'status_user': statusUser,
    };
  }

  // =========================================================================
  // HELPER RBAC EKSPLISIT (TIDAK MENGGUNAKAN `else = karyawan`)
  // =========================================================================

  String get normalizedRole => role.trim().toLowerCase();

  bool get isAdmin => normalizedRole == 'admin';
  bool get isHr => normalizedRole == 'hr';
  bool get isKaryawan => normalizedRole == 'karyawan';
  bool get hasKnownRole => isAdmin || isHr || isKaryawan;

  AppRole get appRole {
    if (isAdmin) return AppRole.admin;
    if (isHr) return AppRole.hr;
    if (isKaryawan) return AppRole.karyawan;
    return AppRole.unknown;
  }

  String get roleDisplayLabel {
    switch (appRole) {
      case AppRole.admin:
        return 'Administrator';
      case AppRole.hr:
        return 'Human Resources (HR)';
      case AppRole.karyawan:
        return 'Karyawan';
      case AppRole.unknown:
        return role.isEmpty ? 'Tidak Dikenal' : 'Tidak Dikenal ($role)';
    }
  }

  String get displayName {
    if (namaLengkap != null && namaLengkap!.trim().isNotEmpty) {
      return namaLengkap!.trim();
    }
    if (username.isEmpty) return 'Pengguna';
    return username[0].toUpperCase() + username.substring(1);
  }

  /// Menampilkan jam operasional dari jadwal aktif `/api/profile` jika tersedia.
  String? get formattedOperationalHours {
    if (jamMasuk == null || jamPulang == null) return null;
    final start = jamMasuk!.length >= 5 ? jamMasuk!.substring(0, 5) : jamMasuk!;
    final end = jamPulang!.length >= 5
        ? jamPulang!.substring(0, 5)
        : jamPulang!;
    return '$start - $end WIB';
  }
}
