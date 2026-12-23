import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../models/attendance_summary_model.dart';
import 'token_storage_service.dart';

/// Hasil operasi API Rekapitulasi Presensi
class AttendanceSummaryResult<T> {
  final bool isSuccess;
  final int? statusCode;
  final String message;
  final T? data;
  final ApiErrorType errorType;
  final PaginatedMeta? pagination;

  const AttendanceSummaryResult._({
    required this.isSuccess,
    required this.message,
    this.statusCode,
    this.data,
    this.errorType = ApiErrorType.none,
    this.pagination,
  });

  factory AttendanceSummaryResult.success(
    T data, {
    String message = 'Berhasil memuat data rekapitulasi.',
    int? statusCode,
    PaginatedMeta? pagination,
  }) {
    return AttendanceSummaryResult._(
      isSuccess: true,
      message: message,
      statusCode: statusCode,
      data: data,
      pagination: pagination,
    );
  }

  factory AttendanceSummaryResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return AttendanceSummaryResult._(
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
}

/// Service API untuk modul Rekapitulasi Presensi Bulanan
/// Endpoint:
/// - GET /api/attendance-summaries (Semua role; karyawan scoping pribadi)
/// - GET /api/attendance-summaries/{id}
/// - POST /api/attendance-summaries/recalculate (Khusus role: hr, throttle:30,1)
class AttendanceSummaryService {
  final ApiClient _apiClient;

  AttendanceSummaryService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Mengambil daftar rekapitulasi presensi bulanan
  Future<AttendanceSummaryResult<List<AttendanceSummaryModel>>> fetchSummaries({
    String? periode,
    int? bulan,
    int? tahun,
    int? idEmployee,
    int? idDepartment,
    int? page,
  }) async {
    final queryParams = <String, String>{};
    int? resolvedBulan = bulan;
    int? resolvedTahun = tahun;
    if ((resolvedBulan == null || resolvedTahun == null) &&
        periode != null &&
        periode.trim().isNotEmpty) {
      final parts = periode.trim().split('-');
      if (parts.length == 2) {
        resolvedTahun ??= int.tryParse(parts[0]);
        resolvedBulan ??= int.tryParse(parts[1]);
      }
    }

    if (resolvedBulan != null) queryParams['bulan'] = resolvedBulan.toString();
    if (resolvedTahun != null) queryParams['tahun'] = resolvedTahun.toString();
    if (idEmployee != null) queryParams['id_employee'] = idEmployee.toString();
    if (idDepartment != null) {
      queryParams['id_department'] = idDepartment.toString();
    }
    if (page != null) queryParams['page'] = page.toString();

    final res = await _apiClient.get(
      ApiConfig.attendanceSummariesUrl,
      queryParameters: queryParams,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(AttendanceSummaryModel.fromJson)
          .toList();
      return AttendanceSummaryResult.success(
        items,
        message: res.message,
        statusCode: res.statusCode,
        pagination: res.extractPaginationMeta(),
      );
    }

    return AttendanceSummaryResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }

  /// Mengambil detail 1 rekapitulasi presensi berdasarkan ID
  Future<AttendanceSummaryResult<AttendanceSummaryModel>> fetchSummaryDetail(
    int idSummary,
  ) async {
    final res = await _apiClient.get(
      ApiConfig.attendanceSummaryDetailUrl(idSummary),
    );

    if (res.isSuccess && res.jsonMap != null) {
      final target = res.jsonMap!['data'] is Map<String, dynamic>
          ? res.jsonMap!['data'] as Map<String, dynamic>
          : res.jsonMap!;
      return AttendanceSummaryResult.success(
        AttendanceSummaryModel.fromJson(target),
        message: res.message,
        statusCode: res.statusCode,
      );
    }

    return AttendanceSummaryResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }

  /// Menjalankan hitung ulang rekapitulasi presensi (`POST /api/attendance-summaries/recalculate` — Khusus HR)
  Future<AttendanceSummaryResult<List<AttendanceSummaryModel>>>
  recalculateSummaries({
    String? periode,
    int? bulan,
    int? tahun,
    int? idEmployee,
  }) async {
    int? resolvedBulan = bulan;
    int? resolvedTahun = tahun;
    if ((resolvedBulan == null || resolvedTahun == null) &&
        periode != null &&
        periode.trim().isNotEmpty) {
      final parts = periode.trim().split('-');
      if (parts.length == 2) {
        resolvedTahun ??= int.tryParse(parts[0]);
        resolvedBulan ??= int.tryParse(parts[1]);
      }
    }

    if (resolvedBulan == null || resolvedTahun == null) {
      return AttendanceSummaryResult.failure(
        'Bulan dan tahun (atau periode YYYY-MM) wajib diisi untuk hitung ulang rekap.',
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final payload = <String, dynamic>{
      'bulan': resolvedBulan,
      'tahun': resolvedTahun,
      'id_employee': ?idEmployee,
    };

    final res = await _apiClient.post(
      ApiConfig.recalculateAttendanceSummariesUrl,
      body: payload,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(AttendanceSummaryModel.fromJson)
          .toList();
      return AttendanceSummaryResult.success(
        items,
        message: res.message,
        statusCode: res.statusCode,
      );
    }

    return AttendanceSummaryResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }
}
