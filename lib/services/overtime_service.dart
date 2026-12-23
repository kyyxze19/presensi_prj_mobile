import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../models/overtime_model.dart';
import 'token_storage_service.dart';

/// Hasil daftar lembur (`GET /api/overtimes`) beserta ringkasan & metadata pagination.
class OvertimeListResult {
  final bool isSuccess;
  final List<OvertimeModel> items;
  final OvertimeSummaryModel? summary;
  final PaginatedMeta? meta;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const OvertimeListResult._({
    required this.isSuccess,
    this.items = const [],
    this.summary,
    this.meta,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory OvertimeListResult.success({
    required List<OvertimeModel> items,
    OvertimeSummaryModel? summary,
    PaginatedMeta? meta,
    String message = 'Daftar lembur berhasil dimuat.',
  }) {
    return OvertimeListResult._(
      isSuccess: true,
      items: items,
      summary: summary,
      meta: meta,
      message: message,
      statusCode: 200,
      errorType: ApiErrorType.none,
    );
  }

  factory OvertimeListResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return OvertimeListResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }
}

/// Hasil operasi satu catatan lembur (`GET /overtimes/{id}`, `approve`, atau `reject`).
class OvertimeDetailResult {
  final bool isSuccess;
  final OvertimeModel? item;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;
  final Map<String, List<String>> fieldErrors;

  const OvertimeDetailResult._({
    required this.isSuccess,
    this.item,
    required this.message,
    this.statusCode,
    required this.errorType,
    this.fieldErrors = const {},
  });

  factory OvertimeDetailResult.success(
    OvertimeModel item, {
    String message = 'Detail lembur berhasil dimuat.',
  }) {
    return OvertimeDetailResult._(
      isSuccess: true,
      item: item,
      message: message,
      statusCode: 200,
      errorType: ApiErrorType.none,
    );
  }

  factory OvertimeDetailResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
    Map<String, List<String>> fieldErrors = const {},
  }) {
    return OvertimeDetailResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
      fieldErrors: fieldErrors,
    );
  }
}

/// Service catatan & persetujuan lembur menggunakan `ApiClient` terpusat.
///
/// Endpoint terverifikasi (`OvertimeController`):
/// - `GET /api/overtimes` (`id_employee`, `status`, `tanggal_mulai`, `tanggal_selesai`, `page`, `per_page`)
/// - `GET /api/overtimes/{id}`
/// - `POST /api/overtimes/{id}/approve` (KHUSUS HR: `durasi_disetujui_menit` required min:1 <= potensi, `catatan_hr` opsional)
/// - `POST /api/overtimes/{id}/reject` (KHUSUS HR: `catatan_hr` opsional)
class OvertimeService {
  final ApiClient _apiClient;

  OvertimeService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Mengambil daftar catatan lembur (`GET /api/overtimes`).
  Future<OvertimeListResult> fetchOvertimes({
    String? status,
    int? idEmployee,
    String? tanggalMulai,
    String? tanggalSelesai,
    int? bulan,
    int? tahun,
    int? page,
    int? perPage,
  }) async {
    final query = <String, String>{};
    if (idEmployee != null && idEmployee > 0) {
      query['id_employee'] = idEmployee.toString();
    }
    if (status != null &&
        status.trim().isNotEmpty &&
        status.trim().toLowerCase() != 'semua') {
      query['status'] = status.trim();
    }
    if (tanggalMulai != null && tanggalMulai.trim().isNotEmpty) {
      query['tanggal_mulai'] = tanggalMulai.trim();
    }
    if (tanggalSelesai != null && tanggalSelesai.trim().isNotEmpty) {
      query['tanggal_selesai'] = tanggalSelesai.trim();
    }
    if (!query.containsKey('tanggal_mulai') &&
        !query.containsKey('tanggal_selesai')) {
      if (tahun != null && bulan != null) {
        final paddedMonth = bulan.toString().padLeft(2, '0');
        final lastDay = DateTime(tahun, bulan + 1, 0).day;
        query['tanggal_mulai'] = '$tahun-$paddedMonth-01';
        query['tanggal_selesai'] =
            '$tahun-$paddedMonth-${lastDay.toString().padLeft(2, '0')}';
      } else if (tahun != null) {
        query['tanggal_mulai'] = '$tahun-01-01';
        query['tanggal_selesai'] = '$tahun-12-31';
      }
    }
    if (page != null) query['page'] = page.toString();
    if (perPage != null) query['per_page'] = perPage.clamp(1, 100).toString();

    final res = await _apiClient.get(
      ApiConfig.overtimesUrl,
      queryParameters: query.isEmpty ? null : query,
    );

    if (!res.isSuccess) {
      return OvertimeListResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    final items = res
        .extractList()
        .whereType<Map<String, dynamic>>()
        .map(OvertimeModel.fromJson)
        .toList();

    OvertimeSummaryModel? summary;
    final rawSummary = res.jsonMap?['summary'];
    if (rawSummary is Map<String, dynamic>) {
      summary = OvertimeSummaryModel.fromJson(rawSummary);
    }

    return OvertimeListResult.success(
      items: items,
      summary: summary,
      meta: res.extractPaginationMeta(),
      message: res.message,
    );
  }

  /// Mengambil detail 1 catatan lembur (`GET /api/overtimes/{id}`).
  Future<OvertimeDetailResult> fetchOvertimeDetail(int idOvertime) async {
    final res = await _apiClient.get(ApiConfig.overtimeDetailUrl(idOvertime));
    if (!res.isSuccess) {
      return OvertimeDetailResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    final map = res.jsonMap;
    final data = map?['data'] is Map<String, dynamic>
        ? map!['data'] as Map<String, dynamic>
        : map;
    if (data == null) {
      return OvertimeDetailResult.failure(
        'Detail lembur tidak ditemukan pada respons server.',
        statusCode: res.statusCode,
        errorType: ApiErrorType.parseError,
      );
    }

    return OvertimeDetailResult.success(
      OvertimeModel.fromJson(data),
      message: res.message,
    );
  }

  /// Menyetujui catatan lembur (`POST /api/overtimes/{id}/approve` — KHUSUS ROLE HR).
  ///
  /// Kontrak backend Laravel (`OvertimeController@approve`):
  /// - `durasi_disetujui_menit`: required, integer, min:1, <= `durasi_potensi_menit`
  /// - `catatan_hr`: nullable, string, max:1000
  Future<OvertimeDetailResult> approveOvertime(
    int idOvertime, {
    required int durasiDisetujuiMenit,
    int? maxPotensiMenit,
    String? catatanHr,
  }) async {
    final durErr = OvertimeApprovalValidator.validateApprovedMinutes(
      durasiDisetujuiMenit.toString(),
      maxPotensiMenit: maxPotensiMenit,
    );
    if (durErr != null) {
      return OvertimeDetailResult.failure(
        durErr,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final noteErr = OvertimeApprovalValidator.validateCatatanHr(catatanHr);
    if (noteErr != null) {
      return OvertimeDetailResult.failure(
        noteErr,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final trimmedNote = catatanHr?.trim();
    final body = <String, dynamic>{
      'durasi_disetujui_menit': durasiDisetujuiMenit,
      if (trimmedNote != null && trimmedNote.isNotEmpty)
        'catatan_hr': trimmedNote,
    };

    final res = await _apiClient.post(
      ApiConfig.overtimeApproveUrl(idOvertime),
      body: body,
    );

    if (!res.isSuccess) {
      return OvertimeDetailResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
        fieldErrors: res.fieldErrors,
      );
    }

    final map = res.jsonMap;
    final data = map?['data'] is Map<String, dynamic>
        ? map!['data'] as Map<String, dynamic>
        : null;

    final updated = data != null
        ? OvertimeModel.fromJson(data)
        : OvertimeModel(
            idOvertime: idOvertime,
            idAttendance: 0,
            tanggalPresensi: '',
            durasiDisetujuiMenit: durasiDisetujuiMenit,
            statusOvertime: 'Disetujui',
            catatanHr: trimmedNote,
          );

    return OvertimeDetailResult.success(updated, message: res.message);
  }

  /// Menolak catatan lembur (`POST /api/overtimes/{id}/reject` — KHUSUS ROLE HR).
  ///
  /// Kontrak backend Laravel (`OvertimeController@reject`):
  /// - `catatan_hr`: nullable, string, max:1000
  Future<OvertimeDetailResult> rejectOvertime(
    int idOvertime, {
    String? catatanHr,
  }) async {
    final noteErr = OvertimeApprovalValidator.validateCatatanHr(catatanHr);
    if (noteErr != null) {
      return OvertimeDetailResult.failure(
        noteErr,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final trimmedNote = catatanHr?.trim();
    final body = <String, dynamic>{
      if (trimmedNote != null && trimmedNote.isNotEmpty)
        'catatan_hr': trimmedNote,
    };

    final res = await _apiClient.post(
      ApiConfig.overtimeRejectUrl(idOvertime),
      body: body,
    );

    if (!res.isSuccess) {
      return OvertimeDetailResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
        fieldErrors: res.fieldErrors,
      );
    }

    final map = res.jsonMap;
    final data = map?['data'] is Map<String, dynamic>
        ? map!['data'] as Map<String, dynamic>
        : null;

    final updated = data != null
        ? OvertimeModel.fromJson(data)
        : OvertimeModel(
            idOvertime: idOvertime,
            idAttendance: 0,
            tanggalPresensi: '',
            durasiDisetujuiMenit: 0,
            statusOvertime: 'Ditolak',
            catatanHr: trimmedNote,
          );

    return OvertimeDetailResult.success(updated, message: res.message);
  }
}
