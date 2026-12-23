import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../models/classification_model.dart';
import 'token_storage_service.dart';

/// Hasil operasi API modul Klasifikasi & Evaluasi Gaussian Naive Bayes
class ClassificationApiResult<T> {
  final bool isSuccess;
  final int? statusCode;
  final String message;
  final T? data;
  final ApiErrorType errorType;
  final PaginatedMeta? pagination;

  /// Diisi pada HTTP 422 ketika fitur summary masih bernilai NULL (mode single)
  final List<String> missingFeatures;

  /// Diisi pada HTTP 422 ketika seluruh summary pada mode batch ditolak karena fitur NULL
  final List<ClassifyRejectedItem> rejected;

  const ClassificationApiResult._({
    required this.isSuccess,
    required this.message,
    this.statusCode,
    this.data,
    this.errorType = ApiErrorType.none,
    this.pagination,
    this.missingFeatures = const [],
    this.rejected = const [],
  });

  factory ClassificationApiResult.success(
    T data, {
    String message = 'Operasi berhasil.',
    int? statusCode,
    PaginatedMeta? pagination,
  }) {
    return ClassificationApiResult._(
      isSuccess: true,
      message: message,
      statusCode: statusCode,
      data: data,
      pagination: pagination,
    );
  }

  factory ClassificationApiResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
    List<String> missingFeatures = const [],
    List<ClassifyRejectedItem> rejected = const [],
  }) {
    return ClassificationApiResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
      missingFeatures: missingFeatures,
      rejected: rejected,
    );
  }

  bool get isNotFound =>
      statusCode == 404 || errorType == ApiErrorType.notFound;
  bool get isUnprocessable =>
      statusCode == 422 || errorType == ApiErrorType.validation;
  bool get isForbidden =>
      statusCode == 403 || errorType == ApiErrorType.forbidden;
  bool get isRateLimited =>
      statusCode == 429 || errorType == ApiErrorType.rateLimited;
  bool get hasMissingFeatures => missingFeatures.isNotEmpty;
  bool get hasRejectedItems => rejected.isNotEmpty;
}

/// Service API untuk modul Klasifikasi & Evaluasi Gaussian Naive Bayes
/// Endpoint:
/// - GET /api/classifications (Semua role; karyawan scoping pribadi)
/// - GET /api/classifications/{id}
/// - POST /api/classifications/classify (Khusus role: hr, throttle:30,1)
/// - GET /api/classifications/evaluation (Khusus role: admin, hr)
class ClassificationService {
  final ApiClient _apiClient;

  ClassificationService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Mengambil daftar hasil klasifikasi (`GET /api/classifications`)
  Future<ClassificationApiResult<List<ClassificationResultModel>>>
  fetchClassifications({
    String? periode,
    int? bulan,
    int? tahun,
    int? idEmployee,
    int? idDepartment,
    String? kelasPrediksi,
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
    if (kelasPrediksi != null && kelasPrediksi.trim().isNotEmpty) {
      queryParams['kelas_prediksi'] = kelasPrediksi.trim();
    }
    if (page != null) queryParams['page'] = page.toString();

    final res = await _apiClient.get(
      ApiConfig.classificationsUrl,
      queryParameters: queryParams,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(ClassificationResultModel.fromJson)
          .toList();
      return ClassificationApiResult.success(
        items,
        message: res.message,
        statusCode: res.statusCode,
        pagination: res.extractPaginationMeta(),
      );
    }

    return _fromErrorResponse(res);
  }

  /// Mengambil detail 1 hasil klasifikasi (`GET /api/classifications/{id}`)
  Future<ClassificationApiResult<ClassificationResultModel>>
  fetchClassificationDetail(int idClassification) async {
    final res = await _apiClient.get(
      ApiConfig.classificationDetailUrl(idClassification),
    );

    if (res.isSuccess && res.jsonMap != null) {
      final target = res.jsonMap!['data'] is Map<String, dynamic>
          ? res.jsonMap!['data'] as Map<String, dynamic>
          : res.jsonMap!;
      return ClassificationApiResult.success(
        ClassificationResultModel.fromJson(target),
        message: res.message,
        statusCode: res.statusCode,
      );
    }

    return _fromErrorResponse(res);
  }

  /// Menyusun body request `POST /api/classifications/classify` sesuai kontrak backend.
  /// Mengembalikan null jika kombinasi parameter tidak valid (mencegah body `{}` atau
  /// `id_employee` tanpa periode).
  static Map<String, dynamic>? buildClassifyPayload({
    int? idSummary,
    int? idEmployee,
    String? periode,
    int? bulan,
    int? tahun,
  }) {
    if (idSummary != null) {
      return {'id_summary': idSummary};
    }

    final cleanPeriode = periode?.trim();
    final hasPeriodeString = cleanPeriode != null && cleanPeriode.isNotEmpty;
    final hasBulanTahun = bulan != null && tahun != null;

    if (!hasPeriodeString && !hasBulanTahun) {
      return null;
    }

    final payload = <String, dynamic>{};
    if (idEmployee != null) {
      payload['id_employee'] = idEmployee;
    }
    if (hasPeriodeString) {
      payload['periode'] = cleanPeriode;
    } else {
      payload['bulan'] = bulan;
      payload['tahun'] = tahun;
    }
    return payload;
  }

  /// Menjalankan klasifikasi Gaussian Naive Bayes (`POST /api/classifications/classify` — Khusus HR)
  Future<ClassificationApiResult<ClassifyResponseModel>> classify({
    int? idSummary,
    int? idEmployee,
    String? periode,
    int? bulan,
    int? tahun,
  }) async {
    final payload = buildClassifyPayload(
      idSummary: idSummary,
      idEmployee: idEmployee,
      periode: periode,
      bulan: bulan,
      tahun: tahun,
    );

    if (payload == null) {
      return ClassificationApiResult.failure(
        'Parameter klasifikasi tidak lengkap. Wajib menyertakan periode (YYYY-MM), bulan & tahun, atau ID summary.',
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final res = await _apiClient.post(ApiConfig.classifyUrl, body: payload);

    if (res.isSuccess && res.jsonMap != null) {
      final model = ClassifyResponseModel.fromJson(res.jsonMap!);
      return ClassificationApiResult.success(
        model,
        message: model.message,
        statusCode: res.statusCode,
      );
    }

    return _fromErrorResponse(res);
  }

  /// Mengambil status & metadata evaluasi model (`GET /api/classifications/evaluation` — Admin & HR)
  Future<ClassificationApiResult<EvaluationResponseModel>>
  fetchEvaluation() async {
    final res = await _apiClient.get(ApiConfig.classificationEvaluationUrl);

    if (res.isSuccess && res.jsonMap != null) {
      final evaluationModel = EvaluationResponseModel.fromJson(res.jsonMap!);
      return ClassificationApiResult.success(
        evaluationModel,
        message: evaluationModel.message,
        statusCode: res.statusCode,
      );
    }

    return _fromErrorResponse(res);
  }

  ClassificationApiResult<T> _fromErrorResponse<T>(ApiResponse res) {
    final rejected = res.rejectedItems
        .map(ClassifyRejectedItem.fromJson)
        .toList();
    return ClassificationApiResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
      missingFeatures: res.missingFeatures,
      rejected: rejected,
    );
  }
}
