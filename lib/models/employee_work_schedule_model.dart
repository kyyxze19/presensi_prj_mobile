import 'employee_model.dart';
import 'work_schedule_model.dart';

/// Validator penempatan jadwal karyawan sesuai `EmployeeWorkScheduleController.php`.
class EmployeeWorkScheduleValidator {
  const EmployeeWorkScheduleValidator._();

  static final RegExp _isoDateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static String? validateEmployeeId(int? idEmployee) {
    if (idEmployee == null || idEmployee <= 0) {
      return 'Karyawan wajib dipilih.';
    }
    return null;
  }

  static String? validateScheduleId(int? idSchedule) {
    if (idSchedule == null || idSchedule <= 0) {
      return 'Jadwal kerja wajib dipilih.';
    }
    return null;
  }

  static String? validateBerlakuMulai(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Tanggal berlaku mulai wajib diisi.';
    }
    if (!_isoDateRegex.hasMatch(trimmed) ||
        DateTime.tryParse(trimmed) == null) {
      return 'Format tanggal berlaku mulai harus YYYY-MM-DD.';
    }
    return null;
  }

  static String? validateBerlakuSampai({
    required String? berlakuMulai,
    required String? berlakuSampai,
  }) {
    final end = berlakuSampai?.trim() ?? '';
    if (end.isEmpty) return null;
    if (!_isoDateRegex.hasMatch(end) || DateTime.tryParse(end) == null) {
      return 'Format tanggal berlaku sampai harus YYYY-MM-DD.';
    }
    final start = berlakuMulai?.trim() ?? '';
    if (start.isNotEmpty && _isoDateRegex.hasMatch(start)) {
      final startDt = DateTime.tryParse(start);
      final endDt = DateTime.tryParse(end);
      if (startDt != null && endDt != null && endDt.isBefore(startDt)) {
        return 'Tanggal berlaku sampai harus sama atau lebih besar dari berlaku mulai.';
      }
    }
    return null;
  }
}

/// Model penempatan jadwal kerja karyawan (`GET /api/employee-work-schedules`).
class EmployeeWorkScheduleModel {
  final int id;
  final int idEmployee;
  final int idSchedule;
  final String berlakuMulai;
  final String? berlakuSampai;
  final EmployeeModel? employee;
  final WorkScheduleModel? workSchedule;

  const EmployeeWorkScheduleModel({
    required this.id,
    required this.idEmployee,
    required this.idSchedule,
    required this.berlakuMulai,
    this.berlakuSampai,
    this.employee,
    this.workSchedule,
  });

  String get employeeDisplayLabel =>
      employee?.displayLabel ?? 'Karyawan #$idEmployee';

  String get scheduleDisplayName =>
      workSchedule?.namaJadwal ?? 'Jadwal #$idSchedule';

  String get formattedRange =>
      berlakuSampai != null && berlakuSampai!.isNotEmpty
      ? '$berlakuMulai s.d. $berlakuSampai'
      : '$berlakuMulai s.d. Seterusnya';

  factory EmployeeWorkScheduleModel.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '0') ?? 0;
    }

    String? normalizeDate(dynamic v) {
      final s = v?.toString().trim();
      if (s == null || s.isEmpty) return null;
      return s.length >= 10 ? s.substring(0, 10) : s;
    }

    final rawEmployee = json['employee'] is Map<String, dynamic>
        ? json['employee'] as Map<String, dynamic>
        : null;
    final rawSchedule = json['work_schedule'] is Map<String, dynamic>
        ? json['work_schedule'] as Map<String, dynamic>
        : (json['workSchedule'] is Map<String, dynamic>
              ? json['workSchedule'] as Map<String, dynamic>
              : null);

    return EmployeeWorkScheduleModel(
      id: parseInt(json['id']),
      idEmployee: parseInt(json['id_employee']),
      idSchedule: parseInt(json['id_schedule']),
      berlakuMulai: normalizeDate(json['berlaku_mulai']) ?? '-',
      berlakuSampai: normalizeDate(json['berlaku_sampai']),
      employee: rawEmployee != null
          ? EmployeeModel.fromJson(rawEmployee)
          : null,
      workSchedule: rawSchedule != null
          ? WorkScheduleModel.fromJson(rawSchedule)
          : null,
    );
  }
}
