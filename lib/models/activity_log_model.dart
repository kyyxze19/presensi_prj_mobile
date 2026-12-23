import '../core/utils/formatters.dart';

/// Ringkasan pengguna pada relasi `user:id_user,username,role` di `ActivityLogController.php`.
class ActivityLogUserSummary {
  final int idUser;
  final String username;
  final String role;

  const ActivityLogUserSummary({
    required this.idUser,
    required this.username,
    required this.role,
  });

  factory ActivityLogUserSummary.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '0') ?? 0;
    }

    return ActivityLogUserSummary(
      idUser: parseInt(json['id_user'] ?? json['id']),
      username: json['username']?.toString().trim() ?? '-',
      role: json['role']?.toString().trim() ?? '-',
    );
  }
}

/// Model log aktivitas sistem (read-only) sesuai `App\Models\ActivityLog`.
class ActivityLogModel {
  final int idLog;
  final int? idUser;
  final String? role;
  final String aksi;
  final String modul;
  final String? targetType;
  final String? targetId;
  final String? deskripsi;
  final dynamic metadata;
  final String? ipAddress;
  final String? userAgent;
  final String? createdAt;
  final ActivityLogUserSummary? user;

  const ActivityLogModel({
    required this.idLog,
    this.idUser,
    this.role,
    required this.aksi,
    required this.modul,
    this.targetType,
    this.targetId,
    this.deskripsi,
    this.metadata,
    this.ipAddress,
    this.userAgent,
    this.createdAt,
    this.user,
  });

  String get actorDisplayLabel {
    if (user != null) return user!.username;
    if (idUser != null) return 'User #$idUser';
    return 'Sistem';
  }

  String get effectiveRole => (role != null && role!.trim().isNotEmpty)
      ? role!.trim().toLowerCase()
      : (user?.role.trim().toLowerCase() ?? '-');

  String get roleLabel {
    switch (effectiveRole) {
      case 'admin':
        return 'Admin';
      case 'hr':
        return 'HR';
      case 'karyawan':
        return 'Karyawan';
      default:
        return effectiveRole.isEmpty ? '-' : effectiveRole;
    }
  }

  /// Nama kelas singkat dari `target_type` (misal `App\Models\Holiday` → `Holiday`).
  String? get shortTargetType {
    if (targetType == null || targetType!.trim().isEmpty) return null;
    final parts = targetType!.trim().split('\\');
    return parts.last;
  }

  String get formattedCreatedAt {
    if (createdAt == null || createdAt!.trim().isEmpty) return '-';
    final parsed = DateTime.tryParse(createdAt!.trim());
    if (parsed == null) return createdAt!.trim();
    final local = parsed.toLocal();
    final datePart = AppFormatters.formatIndonesianDate(local);
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    return '$datePart, $hh:$mm:$ss';
  }

  bool get hasMetadata {
    if (metadata == null) return false;
    if (metadata is Map) return (metadata as Map).isNotEmpty;
    if (metadata is List) return (metadata as List).isNotEmpty;
    return metadata.toString().trim().isNotEmpty;
  }

  factory ActivityLogModel.fromJson(Map<String, dynamic> json) {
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

    final rawUser = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : null;

    return ActivityLogModel(
      idLog: parseNullableInt(json['id_log'] ?? json['id']) ?? 0,
      idUser: parseNullableInt(json['id_user']),
      role: nonEmpty(json['role']),
      aksi: nonEmpty(json['aksi']) ?? '-',
      modul: nonEmpty(json['modul']) ?? '-',
      targetType: nonEmpty(json['target_type']),
      targetId: nonEmpty(json['target_id']),
      deskripsi: nonEmpty(json['deskripsi']),
      metadata: json['metadata'],
      ipAddress: nonEmpty(json['ip_address']),
      userAgent: nonEmpty(json['user_agent']),
      createdAt: nonEmpty(json['created_at']),
      user: rawUser != null ? ActivityLogUserSummary.fromJson(rawUser) : null,
    );
  }
}
