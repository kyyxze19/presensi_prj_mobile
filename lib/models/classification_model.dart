import 'dart:convert';

import 'attendance_summary_model.dart';

/// Validator & konstanta penelitian Gaussian Naive Bayes (`prototype-1.0`)
///
/// Menjaga keselarasan aturan frontend dengan backend Laravel:
/// - 5 fitur penelitian tepat sesuai `gaussian_nb_parameters.json`
/// - 3 label kelas tetap: Disiplin, Cukup Disiplin, Tidak Disiplin
/// - Hanya periode bulanan yang sudah berakhir (`tanggal_selesai < hari ini`)
///   yang boleh diklasifikasikan.
class ClassificationPeriodValidator {
  const ClassificationPeriodValidator._();

  static const List<String> requiredFeatureOrder = [
    'Jumlah Kehadiran',
    'Jumlah Izin',
    'Jumlah Sakit',
    'Hari Kerja Terverifikasi',
    'Persentase Kehadiran',
  ];

  static const List<String> validClasses = [
    'Disiplin',
    'Cukup Disiplin',
    'Tidak Disiplin',
  ];

  static const String prototypeDisclaimer =
      'Model Gaussian Naïve Bayes (prototype-1.0) merupakan prototipe penelitian dengan distribusi kelas sangat tidak seimbang. '
      'Hasil klasifikasi merupakan informasi pendukung evaluasi, bukan keputusan disiplin resmi perusahaan.';

  /// Mengembalikan `true` jika akhir bulan (`year`, `month`) strictly lebih awal
  /// daripada hari ini (`referenceDate`), selaras dengan aturan backend WIB.
  static bool isCompletedPeriod(
    int year,
    int month, {
    DateTime? referenceDate,
  }) {
    if (month < 1 || month > 12 || year < 2000 || year > 2100) {
      return false;
    }
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final endOfMonth = DateTime(year, month + 1, 0);
    return endOfMonth.isBefore(today);
  }

  /// Validasi pesan error jika periode belum berakhir. Mengembalikan `null` jika valid.
  static String? validatePeriod(
    int year,
    int month, {
    DateTime? referenceDate,
  }) {
    if (month < 1 || month > 12 || year < 2000 || year > 2100) {
      return 'Periode bulan/tahun tidak valid.';
    }
    if (!isCompletedPeriod(year, month, referenceDate: referenceDate)) {
      final periodeStr = '$year-${month.toString().padLeft(2, '0')}';
      return 'Periode $periodeStr belum berakhir. Hanya periode yang sudah selesai '
          '(tanggal selesai lebih awal dari hari ini) yang dapat diklasifikasikan.';
    }
    return null;
  }
}

/// Helper parsing `Map<String, double>?` (untuk skor_log_posterior / probabilitas_posterior)
Map<String, double>? parseNullableDoubleMap(dynamic raw) {
  if (raw == null) return null;

  dynamic source = raw;
  if (source is String && source.trim().isNotEmpty) {
    try {
      source = jsonDecode(source);
    } catch (_) {
      return null;
    }
  }

  if (source is! Map) return null;

  final result = <String, double>{};
  source.forEach((key, value) {
    final parsed = parseNullableDouble(value);
    if (parsed != null) {
      result[key.toString()] = parsed;
    }
  });
  return result.isEmpty ? null : result;
}

Map<String, int> parseIntMap(dynamic raw) {
  if (raw is! Map) return const {};
  final result = <String, int>{};
  raw.forEach((key, value) {
    final parsed = parseNullableInt(value);
    if (parsed != null) {
      result[key.toString()] = parsed;
    }
  });
  return result;
}

List<String> parseStringList(dynamic raw) {
  if (raw is! List) return const [];
  return raw.map((e) => e.toString()).toList();
}

/// Model Hasil Klasifikasi Kedisiplinan (GET /api/classifications & detail)
class ClassificationResultModel {
  final int idClassification;
  final int? idSummary;
  final int? idEmployee;
  final String? periode;
  final String kelasPrediksi;
  final String? metode;
  final String? modelVersion;
  final double? probabilitasTertinggi;
  final Map<String, double>? skorLogPosterior;
  final Map<String, double>? probabilitasPosterior;
  final DateTime? tanggalKlasifikasi;
  final String? warning;
  final AttendanceSummaryModel? attendanceSummary;
  final EmployeeBriefModel? employee;

  const ClassificationResultModel({
    required this.idClassification,
    this.idSummary,
    this.idEmployee,
    this.periode,
    required this.kelasPrediksi,
    this.metode,
    this.modelVersion,
    this.probabilitasTertinggi,
    this.skorLogPosterior,
    this.probabilitasPosterior,
    this.tanggalKlasifikasi,
    this.warning,
    this.attendanceSummary,
    this.employee,
  });

  factory ClassificationResultModel.fromJson(Map<String, dynamic> json) {
    final summary = json['attendance_summary'] is Map<String, dynamic>
        ? AttendanceSummaryModel.fromJson(
            json['attendance_summary'] as Map<String, dynamic>,
          )
        : (json['summary'] is Map<String, dynamic>
              ? AttendanceSummaryModel.fromJson(
                  json['summary'] as Map<String, dynamic>,
                )
              : null);

    final directEmployee = json['employee'] is Map<String, dynamic>
        ? EmployeeBriefModel.fromJson(json['employee'] as Map<String, dynamic>)
        : null;

    final rawDate = json['tanggal_klasifikasi'] ?? json['created_at'];
    DateTime? parsedDate;
    if (rawDate != null) {
      parsedDate = DateTime.tryParse(rawDate.toString())?.toLocal();
    }

    return ClassificationResultModel(
      idClassification:
          parseNullableInt(json['id_classification'] ?? json['id']) ?? 0,
      idSummary: parseNullableInt(json['id_summary']) ?? summary?.idSummary,
      idEmployee:
          parseNullableInt(json['id_employee']) ??
          directEmployee?.idEmployee ??
          summary?.idEmployee,
      periode: json['periode']?.toString() ?? summary?.periode,
      kelasPrediksi:
          (json['kelas_prediksi'] ??
                  json['hasil_klasifikasi'] ??
                  json['prediksi'] ??
                  '-')
              .toString(),
      metode: json['metode']?.toString(),
      modelVersion: json['model_version']?.toString(),
      probabilitasTertinggi: parseNullableDouble(
        json['probabilitas_tertinggi'],
      ),
      skorLogPosterior: parseNullableDoubleMap(json['skor_log_posterior']),
      probabilitasPosterior: parseNullableDoubleMap(
        json['probabilitas_posterior'] ?? json['probabilitas'],
      ),
      tanggalKlasifikasi: parsedDate,
      warning: json['warning']?.toString(),
      attendanceSummary: summary,
      employee: directEmployee ?? summary?.employee,
    );
  }

  String get displayPeriode =>
      periode ?? attendanceSummary?.displayPeriode ?? '-';

  String get employeeDisplayName {
    if (employee != null) return employee!.displayName;
    if (attendanceSummary != null) {
      return attendanceSummary!.employeeDisplayName;
    }
    if (idEmployee != null) return 'Karyawan #$idEmployee';
    return '-';
  }

  String get formattedTanggalKlasifikasi {
    if (tanggalKlasifikasi == null) return '-';
    final dt = tanggalKlasifikasi!;
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/$y $hh:$mm';
  }
}

/// Item rekapitulasi yang ditolak pada eksekusi klasifikasi mode batch
class ClassifyRejectedItem {
  final int? idSummary;
  final int? idEmployee;
  final List<String> missingFeatures;
  final String message;

  const ClassifyRejectedItem({
    this.idSummary,
    this.idEmployee,
    required this.missingFeatures,
    required this.message,
  });

  factory ClassifyRejectedItem.fromJson(Map<String, dynamic> json) {
    return ClassifyRejectedItem(
      idSummary: parseNullableInt(json['id_summary']),
      idEmployee: parseNullableInt(json['id_employee']),
      missingFeatures: parseStringList(json['missing_features']),
      message:
          json['message']?.toString() ??
          'Rekap ditolak karena fitur tidak lengkap.',
    );
  }
}

/// Model Response Eksekusi Klasifikasi (POST /api/classifications/classify)
/// Mendukung mode 1 karyawan / 1 summary maupun mode Batch 1 periode.
class ClassifyResponseModel {
  final bool isBatch;
  final String message;
  final int? idEmployee;
  final String? periode;
  final String? kelasPrediksi;
  final Map<String, double>? skorLogPosterior;
  final Map<String, double>? probabilitasPosterior;
  final String? modelVersion;
  final DateTime? tanggalKlasifikasi;
  final Map<String, dynamic>? featuresUsed;
  final String? warning;
  final ClassificationResultModel? data;

  // Field khusus mode batch
  final int? totalDiproses;
  final int? totalDitolak;
  final List<ClassificationResultModel> batchData;
  final List<ClassifyRejectedItem> rejected;

  const ClassifyResponseModel({
    required this.isBatch,
    required this.message,
    this.idEmployee,
    this.periode,
    this.kelasPrediksi,
    this.skorLogPosterior,
    this.probabilitasPosterior,
    this.modelVersion,
    this.tanggalKlasifikasi,
    this.featuresUsed,
    this.warning,
    this.data,
    this.totalDiproses,
    this.totalDitolak,
    this.batchData = const [],
    this.rejected = const [],
  });

  factory ClassifyResponseModel.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final isBatchResponse =
        rawData is List ||
        json.containsKey('total_diproses') ||
        json.containsKey('total_ditolak') ||
        json.containsKey('rejected');

    ClassificationResultModel? singleResult;
    final batchResults = <ClassificationResultModel>[];

    if (rawData is Map<String, dynamic>) {
      singleResult = ClassificationResultModel.fromJson(rawData);
    } else if (rawData is List) {
      for (final item in rawData) {
        if (item is Map<String, dynamic>) {
          batchResults.add(ClassificationResultModel.fromJson(item));
        }
      }
    }

    final rejectedList = <ClassifyRejectedItem>[];
    if (json['rejected'] is List) {
      for (final item in (json['rejected'] as List)) {
        if (item is Map<String, dynamic>) {
          rejectedList.add(ClassifyRejectedItem.fromJson(item));
        }
      }
    }

    DateTime? parsedTanggal;
    if (json['tanggal_klasifikasi'] != null) {
      parsedTanggal = DateTime.tryParse(json['tanggal_klasifikasi'].toString())
          ?.toLocal();
    }

    return ClassifyResponseModel(
      isBatch: isBatchResponse,
      message: json['message']?.toString() ?? 'Klasifikasi berhasil diproses.',
      idEmployee:
          parseNullableInt(json['id_employee']) ?? singleResult?.idEmployee,
      periode: json['periode']?.toString() ?? singleResult?.periode,
      kelasPrediksi:
          json['kelas_prediksi']?.toString() ?? singleResult?.kelasPrediksi,
      skorLogPosterior:
          parseNullableDoubleMap(json['skor_log_posterior']) ??
          singleResult?.skorLogPosterior,
      probabilitasPosterior:
          parseNullableDoubleMap(json['probabilitas_posterior']) ??
          singleResult?.probabilitasPosterior,
      modelVersion:
          json['model_version']?.toString() ?? singleResult?.modelVersion,
      tanggalKlasifikasi: parsedTanggal ?? singleResult?.tanggalKlasifikasi,
      featuresUsed: json['features_used'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(
              json['features_used'] as Map<String, dynamic>,
            )
          : null,
      warning: json['warning']?.toString() ?? singleResult?.warning,
      data: singleResult,
      totalDiproses: parseNullableInt(json['total_diproses']),
      totalDitolak: parseNullableInt(json['total_ditolak']),
      batchData: batchResults,
      rejected: rejectedList,
    );
  }
}

/// Informasi metadata model Gaussian Naive Bayes (pada GET /api/classifications/evaluation)
class ModelInfoModel {
  final String modelName;
  final String modelVersion;
  final String? trainedAtNote;
  final List<String> featureOrder;
  final List<String> classes;
  final Map<String, int> trainingClassCount;
  final String? decisionRule;
  final String? warning;
  final List<String> catatanMetodologis;

  const ModelInfoModel({
    required this.modelName,
    required this.modelVersion,
    this.trainedAtNote,
    required this.featureOrder,
    required this.classes,
    required this.trainingClassCount,
    this.decisionRule,
    this.warning,
    required this.catatanMetodologis,
  });

  factory ModelInfoModel.fromJson(Map<String, dynamic> json) {
    return ModelInfoModel(
      modelName: json['model_name']?.toString() ?? 'Gaussian Naive Bayes',
      modelVersion: json['model_version']?.toString() ?? '-',
      trainedAtNote: json['trained_at_note']?.toString(),
      featureOrder: parseStringList(json['feature_order']),
      classes: parseStringList(json['classes']),
      trainingClassCount: parseIntMap(json['training_class_count']),
      decisionRule: json['decision_rule']?.toString(),
      warning: json['warning']?.toString(),
      catatanMetodologis: parseStringList(json['catatan_metodologis']),
    );
  }
}

/// Item distribusi kelas pada audit_data
class ClassDistributionItem {
  final String label;
  final int count;

  const ClassDistributionItem({required this.label, required this.count});

  factory ClassDistributionItem.fromJson(Map<String, dynamic> json) {
    final label =
        (json['label'] ??
                json['kelas'] ??
                json['kelas_prediksi'] ??
                json['class'] ??
                '-')
            .toString();
    final count =
        parseNullableInt(
          json['total'] ?? json['count'] ?? json['jumlah'] ?? 0,
        ) ??
        0;
    return ClassDistributionItem(label: label, count: count);
  }
}

/// Informasi audit data pada database untuk evaluasi model
class AuditDataModel {
  final int totalSummaries;
  final int labeledSummaries;
  final int unlabeledSummaries;
  final List<ClassDistributionItem> classDistribution;

  const AuditDataModel({
    required this.totalSummaries,
    required this.labeledSummaries,
    required this.unlabeledSummaries,
    required this.classDistribution,
  });

  factory AuditDataModel.fromJson(Map<String, dynamic> json) {
    final distribution = <ClassDistributionItem>[];
    final rawDist = json['class_distribution'];
    if (rawDist is List) {
      for (final item in rawDist) {
        if (item is Map<String, dynamic>) {
          distribution.add(ClassDistributionItem.fromJson(item));
        }
      }
    } else if (rawDist is Map) {
      rawDist.forEach((k, v) {
        distribution.add(
          ClassDistributionItem(
            label: k.toString(),
            count: parseNullableInt(v) ?? 0,
          ),
        );
      });
    }

    return AuditDataModel(
      totalSummaries: parseNullableInt(json['total_summaries']) ?? 0,
      labeledSummaries: parseNullableInt(json['labeled_summaries']) ?? 0,
      unlabeledSummaries: parseNullableInt(json['unlabeled_summaries']) ?? 0,
      classDistribution: distribution,
    );
  }
}

/// Model Response Evaluasi Model (GET /api/classifications/evaluation)
/// Menangani `evaluation == null` dengan aman tanpa crash.
class EvaluationResponseModel {
  final String status;
  final String message;
  final ModelInfoModel? modelInfo;
  final AuditDataModel? auditData;
  final Map<String, dynamic>? evaluation;

  const EvaluationResponseModel({
    required this.status,
    required this.message,
    this.modelInfo,
    this.auditData,
    this.evaluation,
  });

  factory EvaluationResponseModel.fromJson(Map<String, dynamic> json) {
    return EvaluationResponseModel(
      status: json['status']?.toString() ?? 'PROTOTIPE',
      message: json['message']?.toString() ?? '',
      modelInfo: json['model_info'] is Map<String, dynamic>
          ? ModelInfoModel.fromJson(json['model_info'] as Map<String, dynamic>)
          : null,
      auditData: json['audit_data'] is Map<String, dynamic>
          ? AuditDataModel.fromJson(json['audit_data'] as Map<String, dynamic>)
          : null,
      evaluation: json['evaluation'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(
              json['evaluation'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  bool get hasValidEvaluation => evaluation != null && evaluation!.isNotEmpty;
}
