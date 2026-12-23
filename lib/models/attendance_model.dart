import '../core/utils/formatters.dart';
import 'employee_model.dart';
import 'work_location_model.dart';

/// Model data presensi dari backend Laravel
class AttendanceModel {
  final int idAttendance;
  final int idEmployee;
  final int idLocation;
  final String tanggalPresensi;
  final DateTime? waktuMasuk;
  final double? latitudeMasuk;
  final double? longitudeMasuk;
  final double? jarakMasukMeter;
  final DateTime? waktuPulang;
  final double? latitudePulang;
  final double? longitudePulang;
  final double? durasiJamKerja;
  final String statusKehadiran;
  final String? keterangan;
  final String? overtimeStatus;
  final int? overtimePotensiMenit;
  final int? overtimeDisetujuiMenit;
  final String? overtimeCatatan;
  final EmployeeModel? employee;
  final WorkLocationModel? location;

  const AttendanceModel({
    required this.idAttendance,
    required this.idEmployee,
    required this.idLocation,
    required this.tanggalPresensi,
    this.waktuMasuk,
    this.latitudeMasuk,
    this.longitudeMasuk,
    this.jarakMasukMeter,
    this.waktuPulang,
    this.latitudePulang,
    this.longitudePulang,
    this.durasiJamKerja,
    required this.statusKehadiran,
    this.keterangan,
    this.overtimeStatus,
    this.overtimePotensiMenit,
    this.overtimeDisetujuiMenit,
    this.overtimeCatatan,
    this.employee,
    this.location,
  });

  factory AttendanceModel.fromJson(Map<String, dynamic> json) {
    DateTime? parsedWaktuMasuk;
    if (json['waktu_masuk'] != null) {
      parsedWaktuMasuk = DateTime.tryParse(json['waktu_masuk'].toString())
          ?.toLocal();
    }

    DateTime? parsedWaktuPulang;
    if (json['waktu_pulang'] != null) {
      parsedWaktuPulang = DateTime.tryParse(json['waktu_pulang'].toString())
          ?.toLocal();
    }

    int? parseNullableInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    final overtimeRaw = json['overtime_record'] is Map<String, dynamic>
        ? json['overtime_record'] as Map<String, dynamic>
        : null;
    final employeeRaw = json['employee'] is Map<String, dynamic>
        ? json['employee'] as Map<String, dynamic>
        : null;

    return AttendanceModel(
      idAttendance: json['id_attendance'] is int
          ? json['id_attendance'] as int
          : int.tryParse(json['id_attendance']?.toString() ?? '0') ?? 0,
      idEmployee: json['id_employee'] is int
          ? json['id_employee'] as int
          : int.tryParse(json['id_employee']?.toString() ?? '0') ?? 0,
      idLocation: json['id_location'] is int
          ? json['id_location'] as int
          : int.tryParse(json['id_location']?.toString() ?? '0') ?? 0,
      tanggalPresensi: json['tanggal_presensi']?.toString() ?? '',
      waktuMasuk: parsedWaktuMasuk,
      latitudeMasuk: json['latitude_masuk'] != null
          ? (json['latitude_masuk'] is num
                ? (json['latitude_masuk'] as num).toDouble()
                : double.tryParse(json['latitude_masuk'].toString()))
          : null,
      longitudeMasuk: json['longitude_masuk'] != null
          ? (json['longitude_masuk'] is num
                ? (json['longitude_masuk'] as num).toDouble()
                : double.tryParse(json['longitude_masuk'].toString()))
          : null,
      jarakMasukMeter: json['jarak_masuk_meter'] != null
          ? (json['jarak_masuk_meter'] is num
                ? (json['jarak_masuk_meter'] as num).toDouble()
                : double.tryParse(json['jarak_masuk_meter'].toString()))
          : null,
      waktuPulang: parsedWaktuPulang,
      latitudePulang: json['latitude_pulang'] != null
          ? (json['latitude_pulang'] is num
                ? (json['latitude_pulang'] as num).toDouble()
                : double.tryParse(json['latitude_pulang'].toString()))
          : null,
      longitudePulang: json['longitude_pulang'] != null
          ? (json['longitude_pulang'] is num
                ? (json['longitude_pulang'] as num).toDouble()
                : double.tryParse(json['longitude_pulang'].toString()))
          : null,
      durasiJamKerja: json['durasi_jam_kerja'] != null
          ? (json['durasi_jam_kerja'] is num
                ? (json['durasi_jam_kerja'] as num).toDouble()
                : double.tryParse(json['durasi_jam_kerja'].toString()))
          : null,
      statusKehadiran: json['status_kehadiran']?.toString() ?? 'Hadir',
      keterangan: json['keterangan']?.toString(),
      overtimeStatus: overtimeRaw?['status_overtime']?.toString(),
      overtimePotensiMenit: parseNullableInt(
        overtimeRaw?['durasi_potensi_menit'],
      ),
      overtimeDisetujuiMenit: parseNullableInt(
        overtimeRaw?['durasi_disetujui_menit'],
      ),
      overtimeCatatan:
          (overtimeRaw?['catatan_hr'] ?? overtimeRaw?['catatan_admin'])
              ?.toString(),
      employee: employeeRaw != null
          ? EmployeeModel.fromJson(employeeRaw)
          : null,
      location: json['location'] is Map<String, dynamic>
          ? WorkLocationModel.fromJson(json['location'] as Map<String, dynamic>)
          : null,
    );
  }

  String get formattedTanggal =>
      AppFormatters.formatIndonesianDateFromIso(tanggalPresensi);

  bool get hasOvertime =>
      overtimeStatus != null && overtimeStatus!.trim().isNotEmpty;

  String get formattedJamMasuk {
    if (waktuMasuk == null) return '--:--';
    final h = waktuMasuk!.hour.toString().padLeft(2, '0');
    final m = waktuMasuk!.minute.toString().padLeft(2, '0');
    final s = waktuMasuk!.second.toString().padLeft(2, '0');
    return '$h:$m:$s WIB';
  }

  String get formattedJamPulang {
    if (waktuPulang == null) return '--:--';
    final h = waktuPulang!.hour.toString().padLeft(2, '0');
    final m = waktuPulang!.minute.toString().padLeft(2, '0');
    final s = waktuPulang!.second.toString().padLeft(2, '0');
    return '$h:$m:$s WIB';
  }

  String get formattedDurasiKerja {
    if (durasiJamKerja == null) return '-';
    final totalMinutes = (durasiJamKerja! * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h > 0) {
      return '$h jam $m menit';
    } else {
      return '$m menit';
    }
  }
}
