import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/utils/formatters.dart';
import 'employee_model.dart';

/// Validator & konverter input Jadwal Kerja sesuai kontrak `WorkScheduleController.php`.
class WorkScheduleValidator {
  const WorkScheduleValidator._();

  static const int maxNameLength = 100;
  static const int minToleranceMinutes = 0;
  static const int maxToleranceMinutes = 180;
  static const List<String> validTypes = ['reguler', 'shift'];
  static const List<String> validStatuses = ['Aktif', 'Tidak Aktif'];
  static const List<String> validDays = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  /// Mengonversi `TimeOfDay` menjadi string format `HH:mm:00` (`date_format:H:i:s` Laravel).
  static String formatTimeOfDayToHms(TimeOfDay time) {
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    return '$hh:$mm:00';
  }

  /// Mem-parse string `HH:mm:ss` atau `HH:mm` menjadi `TimeOfDay`.
  static TimeOfDay? parseHmsToTimeOfDay(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parts = raw.trim().split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return TimeOfDay(hour: h, minute: m);
  }

  static String? validateNamaJadwal(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Nama jadwal wajib diisi.';
    }
    if (trimmed.length > maxNameLength) {
      return 'Nama jadwal maksimal $maxNameLength karakter.';
    }
    return null;
  }

  static String? validateTipeJadwal(String? value) {
    final trimmed = value?.trim().toLowerCase() ?? '';
    if (!validTypes.contains(trimmed)) {
      return 'Tipe jadwal harus reguler atau shift.';
    }
    return null;
  }

  static String? validateHmsTime(String? value, {required String fieldLabel}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return '$fieldLabel wajib diisi.';
    }
    final regex = RegExp(r'^([01]\d|2[0-3]):[0-5]\d:[0-5]\d$');
    if (!regex.hasMatch(trimmed)) {
      return '$fieldLabel harus berformat HH:mm:ss (contoh: 08:00:00).';
    }
    return null;
  }

  static String? validateToleransiMenit(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Toleransi keterlambatan (menit) wajib diisi.';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null) {
      return 'Toleransi harus berupa bilangan bulat (menit).';
    }
    if (parsed < minToleranceMinutes || parsed > maxToleranceMinutes) {
      return 'Toleransi harus antara $minToleranceMinutes sampai $maxToleranceMinutes menit.';
    }
    return null;
  }

  static String? validateHariKerja(List<String> days) {
    if (days.isEmpty) {
      return 'Pilih minimal 1 hari kerja.';
    }
    for (final d in days) {
      if (!validDays.contains(d)) {
        return 'Hari kerja "$d" tidak valid.';
      }
    }
    return null;
  }

  static String? validateStatus(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!validStatuses.contains(trimmed)) {
      return 'Status jadwal harus Aktif atau Tidak Aktif.';
    }
    return null;
  }
}

/// Model jadwal kerja aktif dari backend (`work_schedules`).
class WorkScheduleModel {
  final int idSchedule;
  final String namaJadwal;
  final String tipeJadwal;
  final String? jamMasuk;
  final String? jamPulang;
  final int? toleransiMenit;
  final List<String> hariKerja;
  final String statusJadwal;

  const WorkScheduleModel({
    required this.idSchedule,
    required this.namaJadwal,
    required this.tipeJadwal,
    this.jamMasuk,
    this.jamPulang,
    this.toleransiMenit,
    required this.hariKerja,
    required this.statusJadwal,
  });

  bool get isActive => statusJadwal.trim().toLowerCase() == 'aktif';

  factory WorkScheduleModel.fromJson(Map<String, dynamic> json) {
    final parsedDays = _parseDays(json['hari_kerja']);

    return WorkScheduleModel(
      idSchedule: _parseInt(json['id_schedule'] ?? json['id']) ?? 0,
      namaJadwal: json['nama_jadwal']?.toString().trim() ?? 'Jadwal Kerja',
      tipeJadwal: json['tipe_jadwal']?.toString().trim() ?? 'reguler',
      jamMasuk: json['jam_masuk']?.toString(),
      jamPulang: json['jam_pulang']?.toString(),
      toleransiMenit: _parseInt(json['toleransi_menit']),
      hariKerja: parsedDays,
      statusJadwal: json['status_jadwal']?.toString().trim() ?? 'Aktif',
    );
  }

  /// Hari libur mingguan dihitung secara dinamis dari komplemen `hari_kerja` (tidak hardcoded).
  List<String> get weeklyOffDays {
    if (hariKerja.isEmpty) return const [];
    final normalizedWorkDays = hariKerja
        .map((d) => d.trim().toLowerCase())
        .toSet();
    return AppFormatters.indonesianDays
        .where((day) => !normalizedWorkDays.contains(day.toLowerCase()))
        .toList();
  }

  bool isWorkingWeekday(int weekday) {
    if (weekday < 1 || weekday > 7 || hariKerja.isEmpty) return false;
    final dayName = AppFormatters.indonesianDays[weekday - 1].toLowerCase();
    return hariKerja.any((d) => d.trim().toLowerCase() == dayName);
  }

  String get formattedJamMasuk => AppFormatters.formatTimeHm(jamMasuk);
  String get formattedJamPulang => AppFormatters.formatTimeHm(jamPulang);

  String get formattedJamKerja {
    if (jamMasuk == null && jamPulang == null) return '-';
    final start = jamMasuk != null && jamMasuk!.length >= 5
        ? jamMasuk!.substring(0, 5)
        : (jamMasuk ?? '-');
    final end = jamPulang != null && jamPulang!.length >= 5
        ? jamPulang!.substring(0, 5)
        : (jamPulang ?? '-');
    return '$start - $end WIB';
  }

  String get tipeJadwalLabel {
    final lower = tipeJadwal.trim().toLowerCase();
    if (lower == 'shift') return 'Shift';
    if (lower == 'reguler' || lower == 'regular') return 'Reguler';
    if (tipeJadwal.isEmpty) return '-';
    return tipeJadwal[0].toUpperCase() + tipeJadwal.substring(1);
  }

  static List<String> _parseDays(dynamic raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final trimmed = raw.trim();
      if (trimmed.startsWith('[')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) {
            return decoded
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList();
          }
        } catch (_) {
          // Fallback split koma bila bukan JSON array valid
        }
      }
      return trimmed
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const [];
  }

  static int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString());
  }
}

/// Validator input Hari Libur / Override Karyawan sesuai `EmployeeDayOffController.php`.
class EmployeeDayOffValidator {
  const EmployeeDayOffValidator._();

  static const int maxAlasanLength = 255;
  static const List<String> validOverrideTypes = ['OFF', 'KERJA'];
  static final RegExp _isoDateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static String? validateEmployeeId(int? idEmployee) {
    if (idEmployee == null || idEmployee <= 0) {
      return 'Karyawan wajib dipilih.';
    }
    return null;
  }

  static String? validateTanggal(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Tanggal wajib diisi.';
    }
    if (!_isoDateRegex.hasMatch(trimmed) ||
        DateTime.tryParse(trimmed) == null) {
      return 'Format tanggal harus YYYY-MM-DD.';
    }
    return null;
  }

  static String? validateTipeOverride(String? value) {
    final trimmed = value?.trim().toUpperCase() ?? '';
    if (!validOverrideTypes.contains(trimmed)) {
      return 'Tipe override harus OFF atau KERJA.';
    }
    return null;
  }

  static String? validateAlasan(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length > maxAlasanLength) {
      return 'Alasan maksimal $maxAlasanLength karakter.';
    }
    return null;
  }
}

/// Model jadwal OFF/override khusus per tanggal milik karyawan (`employee_day_offs`).
/// Backward-compatible dengan `MyScheduleModel` milik Karyawan.
class EmployeeDayOffModel {
  final int idDayOff;
  final int? idEmployee;
  final String tanggal;
  final String tipeOverride;
  final String? alasan;
  final int? createdBy;
  final EmployeeModel? employee;
  final String? creatorUsername;
  final String? creatorRole;

  const EmployeeDayOffModel({
    required this.idDayOff,
    this.idEmployee,
    required this.tanggal,
    this.tipeOverride = 'OFF',
    this.alasan,
    this.createdBy,
    this.employee,
    this.creatorUsername,
    this.creatorRole,
  });

  bool get isWorkOverride => tipeOverride.trim().toUpperCase() == 'KERJA';

  String get employeeDisplayLabel {
    if (employee != null) return employee!.displayLabel;
    if (idEmployee != null) return 'Karyawan #$idEmployee';
    return '-';
  }

  String? get creatorDisplayLabel {
    if (creatorUsername == null || creatorUsername!.trim().isEmpty) return null;
    if (creatorRole != null && creatorRole!.trim().isNotEmpty) {
      return '${creatorUsername!.trim()} (${creatorRole!.trim()})';
    }
    return creatorUsername!.trim();
  }

  factory EmployeeDayOffModel.fromJson(Map<String, dynamic> json) {
    int? parseInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    String normalizeDate(dynamic v) {
      final s = v?.toString().trim() ?? '';
      if (s.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)) {
        return s.substring(0, 10);
      }
      return s;
    }

    final rawEmployee = json['employee'] is Map<String, dynamic>
        ? json['employee'] as Map<String, dynamic>
        : null;
    final rawCreator = json['creator'] is Map<String, dynamic>
        ? json['creator'] as Map<String, dynamic>
        : null;

    final rawTipe = json['tipe_override']?.toString().trim().toUpperCase();
    final tipe = (rawTipe == 'KERJA' || rawTipe == 'OFF') ? rawTipe! : 'OFF';

    return EmployeeDayOffModel(
      idDayOff: parseInt(json['id_day_off'] ?? json['id']) ?? 0,
      idEmployee: parseInt(json['id_employee']),
      tanggal: normalizeDate(json['tanggal'] ?? json['tanggal_off']),
      tipeOverride: tipe,
      alasan: (json['alasan'] ?? json['keterangan'])?.toString(),
      createdBy: parseInt(json['created_by']),
      employee: rawEmployee != null
          ? EmployeeModel.fromJson(rawEmployee)
          : null,
      creatorUsername: rawCreator?['username']?.toString(),
      creatorRole: rawCreator?['role']?.toString(),
    );
  }

  DateTime? get parsedDate => DateTime.tryParse(tanggal);

  String get formattedTanggal =>
      AppFormatters.formatIndonesianDateFromIso(tanggal);
}

/// Status evaluasi jadwal untuk hari ini dari backend (`GET /api/my-schedule`).
class TodayScheduleStatus {
  final String? tanggal;
  final bool? isWorkingDay;
  final String? reason;
  final bool isHoliday;
  final bool isDayOff;
  final String? holidayName;

  const TodayScheduleStatus({
    this.tanggal,
    this.isWorkingDay,
    this.reason,
    this.isHoliday = false,
    this.isDayOff = false,
    this.holidayName,
  });

  factory TodayScheduleStatus.fromJson(Map<String, dynamic> json) {
    final rawWorking = json['is_working_day'] ?? json['hari_kerja'];
    bool? isWorking;
    if (rawWorking is bool) {
      isWorking = rawWorking;
    } else if (rawWorking != null) {
      final str = rawWorking.toString().toLowerCase();
      if (str == 'true' || str == '1') isWorking = true;
      if (str == 'false' || str == '0') isWorking = false;
    }

    final holidayObj = json['holiday'] is Map<String, dynamic>
        ? json['holiday'] as Map<String, dynamic>
        : null;

    return TodayScheduleStatus(
      tanggal: (json['tanggal'] ?? json['date'])?.toString(),
      isWorkingDay: isWorking,
      reason: (json['reason'] ?? json['keterangan'] ?? json['status_label'])
          ?.toString(),
      isHoliday: json['is_holiday'] == true || holidayObj != null,
      isDayOff: json['is_day_off'] == true || json['day_off'] != null,
      holidayName:
          json['holiday_name']?.toString() ??
          holidayObj?['nama_libur']?.toString(),
    );
  }
}

/// Model komposit untuk respons `GET /api/my-schedule`.
class MyScheduleModel {
  final WorkScheduleModel? schedule;
  final String? berlakuMulai;
  final String? berlakuSampai;
  final TodayScheduleStatus? todayStatus;
  final List<EmployeeDayOffModel> dayOffs;
  final String? message;

  const MyScheduleModel({
    this.schedule,
    this.berlakuMulai,
    this.berlakuSampai,
    this.todayStatus,
    this.dayOffs = const [],
    this.message,
  });

  bool get hasSchedule => schedule != null;

  factory MyScheduleModel.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    final assignmentMap = data['assignment'] is Map<String, dynamic>
        ? data['assignment'] as Map<String, dynamic>
        : (data['employee_work_schedule'] is Map<String, dynamic>
              ? data['employee_work_schedule'] as Map<String, dynamic>
              : null);

    Map<String, dynamic>? scheduleMap;
    if (data['schedule'] is Map<String, dynamic>) {
      scheduleMap = data['schedule'] as Map<String, dynamic>;
    } else if (data['work_schedule'] is Map<String, dynamic>) {
      scheduleMap = data['work_schedule'] as Map<String, dynamic>;
    } else if (data['active_schedule'] is Map<String, dynamic>) {
      scheduleMap = data['active_schedule'] as Map<String, dynamic>;
    } else if (assignmentMap?['work_schedule'] is Map<String, dynamic>) {
      scheduleMap = assignmentMap!['work_schedule'] as Map<String, dynamic>;
    } else if (assignmentMap?['schedule'] is Map<String, dynamic>) {
      scheduleMap = assignmentMap!['schedule'] as Map<String, dynamic>;
    } else if (data.containsKey('nama_jadwal') ||
        data.containsKey('jam_masuk')) {
      scheduleMap = data;
    }

    Map<String, dynamic>? todayMap;
    if (data['today'] is Map<String, dynamic>) {
      todayMap = data['today'] as Map<String, dynamic>;
    } else if (data['today_status'] is Map<String, dynamic>) {
      todayMap = data['today_status'] as Map<String, dynamic>;
    } else if (data['day_evaluation'] is Map<String, dynamic>) {
      todayMap = data['day_evaluation'] as Map<String, dynamic>;
    } else if (data['hari_ini'] is Map<String, dynamic>) {
      todayMap = data['hari_ini'] as Map<String, dynamic>;
    } else if (data.containsKey('is_working_day')) {
      todayMap = data;
    }

    final rawDayOffs =
        data['day_offs'] ??
        data['upcoming_day_offs'] ??
        data['employee_day_offs'] ??
        const [];
    final parsedDayOffs = rawDayOffs is List
        ? rawDayOffs
              .whereType<Map<String, dynamic>>()
              .map(EmployeeDayOffModel.fromJson)
              .toList()
        : const <EmployeeDayOffModel>[];

    return MyScheduleModel(
      schedule: scheduleMap != null
          ? WorkScheduleModel.fromJson(scheduleMap)
          : null,
      berlakuMulai: (assignmentMap?['berlaku_mulai'] ?? data['berlaku_mulai'])
          ?.toString(),
      berlakuSampai:
          (assignmentMap?['berlaku_sampai'] ?? data['berlaku_sampai'])
              ?.toString(),
      todayStatus: todayMap != null
          ? TodayScheduleStatus.fromJson(todayMap)
          : null,
      dayOffs: parsedDayOffs,
      message: json['message']?.toString(),
    );
  }
}
