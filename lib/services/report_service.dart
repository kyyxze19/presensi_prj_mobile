import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../models/report_model.dart';
import 'token_storage_service.dart';

/// Callback penyimpan file hasil unduhan ekspor (CSV/PDF).
/// Dapat diinjeksi saat testing tanpa menyentuh platform channel.
typedef ReportFileSaver = Future<String?> Function(ReportExportFile file);

/// Hasil operasi API laporan & ekspor HR.
class ReportApiResult<T> {
  final bool isSuccess;
  final T? data;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const ReportApiResult._({
    required this.isSuccess,
    this.data,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory ReportApiResult.success(
    T data, {
    String message = 'Laporan berhasil dimuat.',
    int? statusCode = 200,
  }) {
    return ReportApiResult._(
      isSuccess: true,
      data: data,
      message: message,
      statusCode: statusCode,
      errorType: ApiErrorType.none,
    );
  }

  factory ReportApiResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return ReportApiResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }

  bool get isForbidden =>
      statusCode == 403 || errorType == ApiErrorType.forbidden;
  bool get isRateLimited =>
      statusCode == 429 || errorType == ApiErrorType.rateLimited;
  bool get isUnauthorized =>
      statusCode == 401 || errorType == ApiErrorType.unauthorized;
}

/// Service Laporan Presensi, Laporan Klasifikasi, & Ekspor CSV/PDF.
///
/// Endpoint terverifikasi (`ReportController.php`):
/// - `GET /api/reports/attendances` (Admin & HR: `bulan`, `tahun`, `id_department?`, `id_employee?`)
/// - `GET /api/reports/attendances/export` (KHUSUS HR: `format=csv|pdf`, `bulan`, `tahun`, `id_department?`, `id_employee?`)
/// - `GET /api/reports/classifications` (Admin & HR: `bulan`, `tahun`, `id_department?`, `id_employee?`, `kelas_prediksi?`)
/// - `GET /api/reports/classifications/export` (KHUSUS HR: `format=csv|pdf`, `bulan`, `tahun`, `id_department?`, `id_employee?`, `kelas_prediksi?`)
class ReportService {
  final ApiClient _apiClient;

  ReportService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Penyimpan file bawaan menggunakan `FilePicker.saveFile`
  /// (kompatibel Android & Desktop tanpa dependency tambahan).
  static Future<String?> saveExportedFile(ReportExportFile file) async {
    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'Simpan ${file.filename}',
      fileName: file.filename,
      bytes: file.bytes,
    );
    return savedUri?.toString();
  }

  /// Mengambil laporan presensi bulanan (`GET /api/reports/attendances`).
  Future<ReportApiResult<AttendanceReportModel>> fetchAttendanceReport({
    required int bulan,
    required int tahun,
    int? idDepartment,
    int? idEmployee,
  }) async {
    if (bulan < 1 || bulan > 12 || tahun < 2000 || tahun > 2100) {
      return ReportApiResult.failure(
        'Parameter bulan atau tahun tidak valid.',
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final queryParams = <String, String>{
      'bulan': bulan.toString(),
      'tahun': tahun.toString(),
    };
    if (idDepartment != null) {
      queryParams['id_department'] = idDepartment.toString();
    }
    if (idEmployee != null) {
      queryParams['id_employee'] = idEmployee.toString();
    }

    final res = await _apiClient.get(
      ApiConfig.reportsAttendancesUrl,
      queryParameters: queryParams,
    );

    if (res.isSuccess && res.jsonMap != null) {
      final report = AttendanceReportModel.fromJson(res.jsonMap!);
      return ReportApiResult.success(
        report,
        message: report.message,
        statusCode: res.statusCode,
      );
    }

    return ReportApiResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }

  /// Mengunduh ekspor laporan presensi CSV/PDF (`GET /api/reports/attendances/export` — KHUSUS HR).
  Future<ReportApiResult<ReportExportFile>> exportAttendanceReport({
    required String format,
    required int bulan,
    required int tahun,
    int? idDepartment,
    int? idEmployee,
  }) async {
    final normalizedFormat = format.trim().toLowerCase();
    if (normalizedFormat != 'csv' && normalizedFormat != 'pdf') {
      return ReportApiResult.failure(
        'Format ekspor harus csv atau pdf.',
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final queryParams = <String, String>{
      'format': normalizedFormat,
      'bulan': bulan.toString(),
      'tahun': tahun.toString(),
    };
    if (idDepartment != null) {
      queryParams['id_department'] = idDepartment.toString();
    }
    if (idEmployee != null) {
      queryParams['id_employee'] = idEmployee.toString();
    }

    final res = await _apiClient.downloadBytes(
      ApiConfig.reportsAttendancesExportUrl,
      queryParameters: queryParams,
    );

    if (res.isSuccess && res.bytes != null) {
      final periode = '$tahun-${bulan.toString().padLeft(2, '0')}';
      final fallbackName = 'laporan_presensi_$periode.$normalizedFormat';
      final filename = _extractFilename(res.responseHeaders) ?? fallbackName;
      final contentType =
          res.responseHeaders['content-type'] ??
          (normalizedFormat == 'pdf'
              ? 'application/pdf'
              : 'text/csv; charset=UTF-8');

      return ReportApiResult.success(
        ReportExportFile(
          filename: filename,
          format: normalizedFormat,
          contentType: contentType,
          bytes: Uint8List.fromList(res.bytes!),
        ),
        message: 'Ekspor $filename berhasil diunduh.',
        statusCode: res.statusCode,
      );
    }

    return ReportApiResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }

  /// Mengambil laporan klasifikasi kedisiplinan (`GET /api/reports/classifications`).
  Future<ReportApiResult<ClassificationReportModel>> fetchClassificationReport({
    required int bulan,
    required int tahun,
    int? idDepartment,
    int? idEmployee,
    String? kelasPrediksi,
  }) async {
    if (bulan < 1 || bulan > 12 || tahun < 2000 || tahun > 2100) {
      return ReportApiResult.failure(
        'Parameter bulan atau tahun tidak valid.',
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final queryParams = <String, String>{
      'bulan': bulan.toString(),
      'tahun': tahun.toString(),
    };
    if (idDepartment != null) {
      queryParams['id_department'] = idDepartment.toString();
    }
    if (idEmployee != null) {
      queryParams['id_employee'] = idEmployee.toString();
    }
    if (kelasPrediksi != null && kelasPrediksi.trim().isNotEmpty) {
      queryParams['kelas_prediksi'] = kelasPrediksi.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.reportsClassificationsUrl,
      queryParameters: queryParams,
    );

    if (res.isSuccess && res.jsonMap != null) {
      final report = ClassificationReportModel.fromJson(res.jsonMap!);
      return ReportApiResult.success(
        report,
        message: report.message,
        statusCode: res.statusCode,
      );
    }

    return ReportApiResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }

  /// Mengunduh ekspor laporan klasifikasi CSV/PDF (`GET /api/reports/classifications/export` — KHUSUS HR).
  Future<ReportApiResult<ReportExportFile>> exportClassificationReport({
    required String format,
    required int bulan,
    required int tahun,
    int? idDepartment,
    int? idEmployee,
    String? kelasPrediksi,
  }) async {
    final normalizedFormat = format.trim().toLowerCase();
    if (normalizedFormat != 'csv' && normalizedFormat != 'pdf') {
      return ReportApiResult.failure(
        'Format ekspor harus csv atau pdf.',
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final queryParams = <String, String>{
      'format': normalizedFormat,
      'bulan': bulan.toString(),
      'tahun': tahun.toString(),
    };
    if (idDepartment != null) {
      queryParams['id_department'] = idDepartment.toString();
    }
    if (idEmployee != null) {
      queryParams['id_employee'] = idEmployee.toString();
    }
    if (kelasPrediksi != null && kelasPrediksi.trim().isNotEmpty) {
      queryParams['kelas_prediksi'] = kelasPrediksi.trim();
    }

    final res = await _apiClient.downloadBytes(
      ApiConfig.reportsClassificationsExportUrl,
      queryParameters: queryParams,
    );

    if (res.isSuccess && res.bytes != null) {
      final periode = '$tahun-${bulan.toString().padLeft(2, '0')}';
      final fallbackName = 'laporan_klasifikasi_$periode.$normalizedFormat';
      final filename = _extractFilename(res.responseHeaders) ?? fallbackName;
      final contentType =
          res.responseHeaders['content-type'] ??
          (normalizedFormat == 'pdf'
              ? 'application/pdf'
              : 'text/csv; charset=UTF-8');

      return ReportApiResult.success(
        ReportExportFile(
          filename: filename,
          format: normalizedFormat,
          contentType: contentType,
          bytes: Uint8List.fromList(res.bytes!),
        ),
        message: 'Ekspor $filename berhasil diunduh.',
        statusCode: res.statusCode,
      );
    }

    return ReportApiResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }

  /// Mengekstrak nama file dari header `Content-Disposition` (jika tersedia).
  static String? _extractFilename(Map<String, String> headers) {
    final disposition =
        headers['content-disposition'] ?? headers['Content-Disposition'] ?? '';
    if (disposition.isEmpty) return null;

    final match = RegExp(
      r'''filename\*?=(?:UTF-8'')?["']?([^"';\r\n]+)["']?''',
      caseSensitive: false,
    ).firstMatch(disposition);
    final extracted = match?.group(1)?.trim();
    if (extracted == null || extracted.isEmpty) return null;
    return extracted;
  }
}
