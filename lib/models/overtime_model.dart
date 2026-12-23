import '../core/utils/formatters.dart';

/// Validator persetujuan & penolakan lembur selaras kontrak `OvertimeController@approve|reject`:
/// - `durasi_disetujui_menit`: required, integer, min:1, maksimal `durasi_potensi_menit`
/// - `catatan_hr`: nullable, string, maksimal 1000 karakter
class OvertimeApprovalValidator {
  const OvertimeApprovalValidator._();

  static const int maxNoteLength = 1000;

  static String? validateApprovedMinutes(
    String? rawValue, {
    int? maxPotensiMenit,
  }) {
    final trimmed = rawValue?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Durasi lembur yang disetujui (menit) wajib diisi.';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null) {
      return 'Durasi lembur harus berupa bilangan bulat (menit).';
    }
    if (parsed < 1) {
      return 'Durasi lembur yang disetujui minimal 1 menit.';
    }
    if (maxPotensiMenit != null &&
        maxPotensiMenit > 0 &&
        parsed > maxPotensiMenit) {
      return 'Durasi disetujui ($parsed menit) tidak boleh melebihi durasi potensi ($maxPotensiMenit menit).';
    }
    return null;
  }

  static String? validateCatatanHr(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length > maxNoteLength) {
      return 'Catatan HR tidak boleh melebihi $maxNoteLength karakter.';
    }
    return null;
  }
}

/// Ringkasan statistik lembur dari respons `GET /api/overtimes`.
class OvertimeSummaryModel {
  final int totalRecords;
  final int totalPotensiMenit;
  final int totalDisetujuiMenit;

  const OvertimeSummaryModel({
    required this.totalRecords,
    required this.totalPotensiMenit,
    required this.totalDisetujuiMenit,
  });

  factory OvertimeSummaryModel.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '0') ?? 0;
    }

    return OvertimeSummaryModel(
      totalRecords: parseInt(json['total_records']),
      totalPotensiMenit: parseInt(json['total_potensi_menit']),
      totalDisetujuiMenit: parseInt(json['total_disetujui_menit']),
    );
  }

  String get formattedTotalPotensi =>
      AppFormatters.formatDurationMinutes(totalPotensiMenit);

  String get formattedTotalDisetujui =>
      AppFormatters.formatDurationMinutes(totalDisetujuiMenit);
}

/// Model catatan lembur dari `GET /api/overtimes` & `GET /api/overtimes/{id}`.
class OvertimeModel {
  final int idOvertime;
  final int idAttendance;
  final int? idEmployee;
  final String? employeeName;
  final String? employeeCode;
  final String? departmentName;
  final String? positionName;
  final String tanggalPresensi;
  final String? waktuMulaiPotensi;
  final String? waktuSelesaiPotensi;
  final int? durasiPotensiMenit;
  final int? durasiDisetujuiMenit;
  final String statusOvertime;
  final String? catatanHr;
  final String? approverName;
  final String? approverRole;
  final String? locationName;
  final String? waktuMasukAttendance;
  final String? waktuPulangAttendance;

  const OvertimeModel({
    required this.idOvertime,
    required this.idAttendance,
    this.idEmployee,
    this.employeeName,
    this.employeeCode,
    this.departmentName,
    this.positionName,
    required this.tanggalPresensi,
    this.waktuMulaiPotensi,
    this.waktuSelesaiPotensi,
    this.durasiPotensiMenit,
    this.durasiDisetujuiMenit,
    required this.statusOvertime,
    this.catatanHr,
    this.approverName,
    this.approverRole,
    this.locationName,
    this.waktuMasukAttendance,
    this.waktuPulangAttendance,
  });

  factory OvertimeModel.fromJson(Map<String, dynamic> json) {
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

    final attendance = json['attendance'] is Map<String, dynamic>
        ? json['attendance'] as Map<String, dynamic>
        : null;
    final employee = attendance?['employee'] is Map<String, dynamic>
        ? attendance!['employee'] as Map<String, dynamic>
        : (json['employee'] is Map<String, dynamic>
              ? json['employee'] as Map<String, dynamic>
              : null);
    final department = employee?['department'] is Map<String, dynamic>
        ? employee!['department'] as Map<String, dynamic>
        : null;
    final position = employee?['position'] is Map<String, dynamic>
        ? employee!['position'] as Map<String, dynamic>
        : null;
    final location = attendance?['location'] is Map<String, dynamic>
        ? attendance!['location'] as Map<String, dynamic>
        : null;
    final approver = json['approver'] is Map<String, dynamic>
        ? json['approver'] as Map<String, dynamic>
        : null;

    final rawTanggal =
        (json['tanggal_lembur'] ??
                json['tanggal_presensi'] ??
                attendance?['tanggal_presensi'] ??
                '')
            .toString();

    final rawNote = (json['catatan_hr'] ?? json['catatan_admin'])
        ?.toString()
        .trim();

    return OvertimeModel(
      idOvertime: parseNullableInt(json['id_overtime'] ?? json['id']) ?? 0,
      idAttendance: parseNullableInt(json['id_attendance']) ?? 0,
      idEmployee: parseNullableInt(
        attendance?['id_employee'] ?? employee?['id_employee'],
      ),
      employeeName: nonEmpty(employee?['nama_karyawan']),
      employeeCode: nonEmpty(employee?['employee_code']),
      departmentName:
          nonEmpty(department?['nama_departemen']) ??
          nonEmpty(employee?['unit_kerja']),
      positionName: nonEmpty(position?['nama_jabatan']),
      tanggalPresensi: rawTanggal,
      waktuMulaiPotensi: nonEmpty(
        json['waktu_mulai_potensi'] ?? json['jam_mulai'],
      ),
      waktuSelesaiPotensi: nonEmpty(
        json['waktu_selesai_potensi'] ?? json['jam_selesai'],
      ),
      durasiPotensiMenit: parseNullableInt(
        json['durasi_potensi_menit'] ?? json['durasi_menit'],
      ),
      durasiDisetujuiMenit: parseNullableInt(json['durasi_disetujui_menit']),
      statusOvertime: nonEmpty(json['status_overtime']) ?? 'Menunggu',
      catatanHr: (rawNote != null && rawNote.isNotEmpty) ? rawNote : null,
      approverName: nonEmpty(approver?['username']),
      approverRole: nonEmpty(approver?['role']),
      locationName: nonEmpty(location?['nama_lokasi']),
      waktuMasukAttendance: nonEmpty(attendance?['waktu_masuk']),
      waktuPulangAttendance: nonEmpty(attendance?['waktu_pulang']),
    );
  }

  String get displayEmployeeName {
    if (employeeName != null) return employeeName!;
    if (idEmployee != null) return 'Karyawan #$idEmployee';
    return 'Karyawan';
  }

  String get formattedTanggal =>
      AppFormatters.formatIndonesianDateFromIso(tanggalPresensi);

  String get formattedJamMulai => AppFormatters.formatTimeHm(waktuMulaiPotensi);

  String get formattedJamSelesai =>
      AppFormatters.formatTimeHm(waktuSelesaiPotensi);

  String get formattedJamMasukAttendance =>
      AppFormatters.formatTimeHm(waktuMasukAttendance);

  String get formattedJamPulangAttendance =>
      AppFormatters.formatTimeHm(waktuPulangAttendance);

  String get formattedRentangJam {
    if (waktuMulaiPotensi == null && waktuSelesaiPotensi == null) return '-';
    return '$formattedJamMulai - $formattedJamSelesai';
  }

  String get formattedDurasiPotensi =>
      AppFormatters.formatDurationMinutes(durasiPotensiMenit);

  String get formattedDurasiDisetujui =>
      AppFormatters.formatDurationMinutes(durasiDisetujuiMenit);

  bool get isApproved => statusOvertime.trim().toLowerCase() == 'disetujui';
  bool get isRejected => statusOvertime.trim().toLowerCase() == 'ditolak';
  bool get isPending => statusOvertime.trim().toLowerCase() == 'menunggu';
}
