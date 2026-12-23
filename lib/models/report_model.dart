import 'dart:typed_data';

import 'attendance_summary_model.dart';
import 'classification_model.dart';

/// Ringkasan statistik Laporan Presensi Bulanan (`GET /api/reports/attendances`).
class AttendanceReportSummaryModel {
  final int totalKaryawan;
  final int totalHadir;
  final int totalTerlambat;
  final int totalIzin;
  final int totalSakit;
  final int totalAlpha;
  final double totalDurasiJamKerja;

  const AttendanceReportSummaryModel({
    required this.totalKaryawan,
    required this.totalHadir,
    required this.totalTerlambat,
    required this.totalIzin,
    required this.totalSakit,
    required this.totalAlpha,
    required this.totalDurasiJamKerja,
  });

  factory AttendanceReportSummaryModel.fromJson(Map<String, dynamic> json) {
    return AttendanceReportSummaryModel(
      totalKaryawan: parseNullableInt(json['total_karyawan']) ?? 0,
      totalHadir: parseNullableInt(json['total_hadir']) ?? 0,
      totalTerlambat: parseNullableInt(json['total_terlambat']) ?? 0,
      totalIzin: parseNullableInt(json['total_izin']) ?? 0,
      totalSakit: parseNullableInt(json['total_sakit']) ?? 0,
      totalAlpha: parseNullableInt(json['total_alpha']) ?? 0,
      totalDurasiJamKerja:
          parseNullableDouble(json['total_durasi_jam_kerja']) ?? 0.0,
    );
  }
}

/// Model Respons Laporan Presensi Bulanan (`GET /api/reports/attendances`).
class AttendanceReportModel {
  final String message;
  final String periode;
  final String tanggalMulai;
  final String tanggalSelesai;
  final AttendanceReportSummaryModel summary;
  final List<AttendanceSummaryModel> rows;

  const AttendanceReportModel({
    required this.message,
    required this.periode,
    required this.tanggalMulai,
    required this.tanggalSelesai,
    required this.summary,
    required this.rows,
  });

  factory AttendanceReportModel.fromJson(Map<String, dynamic> json) {
    final rawRows = json['data'];
    final rows = <AttendanceSummaryModel>[];
    if (rawRows is List) {
      for (final item in rawRows) {
        if (item is Map<String, dynamic>) {
          rows.add(AttendanceSummaryModel.fromJson(item));
        }
      }
    }

    final rawSummary = json['summary'];
    final summary = rawSummary is Map<String, dynamic>
        ? AttendanceReportSummaryModel.fromJson(rawSummary)
        : AttendanceReportSummaryModel(
            totalKaryawan: rows.length,
            totalHadir: 0,
            totalTerlambat: 0,
            totalIzin: 0,
            totalSakit: 0,
            totalAlpha: 0,
            totalDurasiJamKerja: 0.0,
          );

    return AttendanceReportModel(
      message:
          json['message']?.toString() ??
          'Laporan presensi bulanan berhasil diambil.',
      periode: json['periode']?.toString() ?? '-',
      tanggalMulai: json['tanggal_mulai']?.toString() ?? '-',
      tanggalSelesai: json['tanggal_selesai']?.toString() ?? '-',
      summary: summary,
      rows: rows,
    );
  }
}

/// Ringkasan statistik Laporan Klasifikasi (`GET /api/reports/classifications`).
class ClassificationReportSummaryModel {
  final int totalKaryawanDiklasifikasi;
  final Map<String, int> distribusiKelas;

  const ClassificationReportSummaryModel({
    required this.totalKaryawanDiklasifikasi,
    required this.distribusiKelas,
  });

  factory ClassificationReportSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawDist = json['distribusi_kelas'];
    final dist = <String, int>{
      'Disiplin': 0,
      'Cukup Disiplin': 0,
      'Tidak Disiplin': 0,
    };
    if (rawDist is Map) {
      rawDist.forEach((k, v) {
        dist[k.toString()] = parseNullableInt(v) ?? 0;
      });
    }

    return ClassificationReportSummaryModel(
      totalKaryawanDiklasifikasi:
          parseNullableInt(json['total_karyawan_diklasifikasi']) ?? 0,
      distribusiKelas: dist,
    );
  }

  int countFor(String kelas) => distribusiKelas[kelas] ?? 0;
}

/// Model Respons Laporan Klasifikasi Kedisiplinan (`GET /api/reports/classifications`).
class ClassificationReportModel {
  final String message;
  final String periode;
  final String tanggalMulai;
  final String tanggalSelesai;
  final ClassificationReportSummaryModel summary;
  final String disclaimer;
  final List<ClassificationResultModel> rows;

  const ClassificationReportModel({
    required this.message,
    required this.periode,
    required this.tanggalMulai,
    required this.tanggalSelesai,
    required this.summary,
    required this.disclaimer,
    required this.rows,
  });

  factory ClassificationReportModel.fromJson(Map<String, dynamic> json) {
    final rawRows = json['data'];
    final rows = <ClassificationResultModel>[];
    if (rawRows is List) {
      for (final item in rawRows) {
        if (item is Map<String, dynamic>) {
          rows.add(ClassificationResultModel.fromJson(item));
        }
      }
    }

    final rawSummary = json['summary'];
    final summary = rawSummary is Map<String, dynamic>
        ? ClassificationReportSummaryModel.fromJson(rawSummary)
        : ClassificationReportSummaryModel(
            totalKaryawanDiklasifikasi: rows.length,
            distribusiKelas: const {
              'Disiplin': 0,
              'Cukup Disiplin': 0,
              'Tidak Disiplin': 0,
            },
          );

    return ClassificationReportModel(
      message:
          json['message']?.toString() ??
          'Laporan klasifikasi kedisiplinan berhasil diambil.',
      periode: json['periode']?.toString() ?? '-',
      tanggalMulai: json['tanggal_mulai']?.toString() ?? '-',
      tanggalSelesai: json['tanggal_selesai']?.toString() ?? '-',
      summary: summary,
      disclaimer:
          json['disclaimer']?.toString() ??
          ClassificationPeriodValidator.prototypeDisclaimer,
      rows: rows,
    );
  }
}

/// File hasil unduhan ekspor CSV/PDF dari backend (`GET /api/reports/*/export`).
class ReportExportFile {
  final String filename;
  final String format;
  final String contentType;
  final Uint8List bytes;

  const ReportExportFile({
    required this.filename,
    required this.format,
    required this.contentType,
    required this.bytes,
  });

  int get sizeBytes => bytes.length;
}
