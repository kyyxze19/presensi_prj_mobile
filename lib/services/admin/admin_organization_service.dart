import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';
import '../../models/department_model.dart';
import '../../models/position_model.dart';
import '../token_storage_service.dart';

/// Hasil operasi daftar terpaginasi pada modul CRUD Admin.
class AdminListResult<T> {
  final bool isSuccess;
  final List<T> items;
  final PaginatedMeta? meta;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const AdminListResult._({
    required this.isSuccess,
    this.items = const [],
    this.meta,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory AdminListResult.success({
    required List<T> items,
    PaginatedMeta? meta,
    String message = 'Data berhasil diambil.',
    int? statusCode = 200,
  }) {
    return AdminListResult._(
      isSuccess: true,
      items: items,
      meta: meta,
      message: message,
      statusCode: statusCode,
      errorType: ApiErrorType.none,
    );
  }

  factory AdminListResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return AdminListResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }
}

/// Hasil operasi detail / create / update / delete pada modul CRUD Admin.
class AdminActionResult<T> {
  final bool isSuccess;
  final T? data;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;
  final Map<String, List<String>> fieldErrors;

  const AdminActionResult._({
    required this.isSuccess,
    this.data,
    required this.message,
    this.statusCode,
    required this.errorType,
    this.fieldErrors = const {},
  });

  factory AdminActionResult.success({
    T? data,
    required String message,
    int? statusCode = 200,
  }) {
    return AdminActionResult._(
      isSuccess: true,
      data: data,
      message: message,
      statusCode: statusCode,
      errorType: ApiErrorType.none,
    );
  }

  factory AdminActionResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
    Map<String, List<String>> fieldErrors = const {},
  }) {
    return AdminActionResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
      fieldErrors: fieldErrors,
    );
  }

  bool get isValidationError =>
      statusCode == 422 || errorType == ApiErrorType.validation;
  bool get isForbidden =>
      statusCode == 403 || errorType == ApiErrorType.forbidden;
  bool get isUnauthorized =>
      statusCode == 401 || errorType == ApiErrorType.unauthorized;
  bool get isNotFound =>
      statusCode == 404 || errorType == ApiErrorType.notFound;

  /// Mengambil pesan error pertama untuk field tertentu dari HTTP 422 Laravel.
  String? firstFieldError(String field) {
    final errors = fieldErrors[field];
    if (errors == null || errors.isEmpty) return null;
    return errors.first;
  }
}

/// Service CRUD khusus Admin untuk Master Data Organisasi (Departemen & Jabatan).
///
/// Endpoint terverifikasi (`DepartmentController.php` & `PositionController.php`):
/// - `GET /api/departments` (`status_departemen?`, `page`, `per_page`)
/// - `GET /api/departments/{id}`
/// - `POST /api/departments`
/// - `PUT /api/departments/{id}`
/// - `DELETE /api/departments/{id}`
/// - `GET /api/positions` (`status_jabatan?`, `page`, `per_page`)
/// - `GET /api/positions/{id}`
/// - `POST /api/positions`
/// - `PUT /api/positions/{id}`
/// - `DELETE /api/positions/{id}`
class AdminOrganizationService {
  final ApiClient _apiClient;

  AdminOrganizationService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  // =========================================================================
  // DEPARTMENTS
  // =========================================================================

  Future<AdminListResult<DepartmentModel>> fetchDepartments({
    String? statusDepartemen,
    int page = 1,
    int perPage = 15,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.toString(),
    };
    if (statusDepartemen != null && statusDepartemen.trim().isNotEmpty) {
      query['status_departemen'] = statusDepartemen.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.departmentsUrl,
      queryParameters: query,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(DepartmentModel.fromJson)
          .toList();
      return AdminListResult.success(
        items: items,
        meta: res.extractPaginationMeta(),
        message: res.message,
        statusCode: res.statusCode,
      );
    }

    return AdminListResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }

  Future<AdminActionResult<DepartmentModel>> fetchDepartmentDetail(
    int id,
  ) async {
    final res = await _apiClient.get(ApiConfig.departmentDetailUrl(id));
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: DepartmentModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<DepartmentModel>> createDepartment({
    required String kodeDepartemen,
    required String namaDepartemen,
    String? deskripsi,
    String statusDepartemen = 'Aktif',
  }) async {
    final cleanDesc = deskripsi?.trim();
    final body = <String, dynamic>{
      'kode_departemen': kodeDepartemen.trim(),
      'nama_departemen': namaDepartemen.trim(),
      'deskripsi': (cleanDesc == null || cleanDesc.isEmpty) ? null : cleanDesc,
      'status_departemen': statusDepartemen.trim(),
    };

    final res = await _apiClient.post(ApiConfig.departmentsUrl, body: body);
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? DepartmentModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<DepartmentModel>> updateDepartment(
    int id, {
    String? kodeDepartemen,
    String? namaDepartemen,
    String? deskripsi,
    bool includeDeskripsi = false,
    String? statusDepartemen,
  }) async {
    final body = <String, dynamic>{};
    if (kodeDepartemen != null) {
      body['kode_departemen'] = kodeDepartemen.trim();
    }
    if (namaDepartemen != null) {
      body['nama_departemen'] = namaDepartemen.trim();
    }
    if (includeDeskripsi || deskripsi != null) {
      final cleanDesc = deskripsi?.trim();
      body['deskripsi'] = (cleanDesc == null || cleanDesc.isEmpty)
          ? null
          : cleanDesc;
    }
    if (statusDepartemen != null) {
      body['status_departemen'] = statusDepartemen.trim();
    }

    final res = await _apiClient.put(
      ApiConfig.departmentDetailUrl(id),
      body: body,
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? DepartmentModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<void>> deleteDepartment(int id) async {
    final res = await _apiClient.delete(ApiConfig.departmentDetailUrl(id));
    if (res.isSuccess) {
      return AdminActionResult.success(
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  // =========================================================================
  // POSITIONS
  // =========================================================================

  Future<AdminListResult<PositionModel>> fetchPositions({
    String? statusJabatan,
    int page = 1,
    int perPage = 15,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.toString(),
    };
    if (statusJabatan != null && statusJabatan.trim().isNotEmpty) {
      query['status_jabatan'] = statusJabatan.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.positionsUrl,
      queryParameters: query,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(PositionModel.fromJson)
          .toList();
      return AdminListResult.success(
        items: items,
        meta: res.extractPaginationMeta(),
        message: res.message,
        statusCode: res.statusCode,
      );
    }

    return AdminListResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }

  Future<AdminActionResult<PositionModel>> fetchPositionDetail(int id) async {
    final res = await _apiClient.get(ApiConfig.positionDetailUrl(id));
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: PositionModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<PositionModel>> createPosition({
    required String kodeJabatan,
    required String namaJabatan,
    String? levelJabatan,
    String? deskripsi,
    String statusJabatan = 'Aktif',
  }) async {
    final cleanLevel = levelJabatan?.trim();
    final cleanDesc = deskripsi?.trim();
    final body = <String, dynamic>{
      'kode_jabatan': kodeJabatan.trim(),
      'nama_jabatan': namaJabatan.trim(),
      'level_jabatan': (cleanLevel == null || cleanLevel.isEmpty)
          ? null
          : cleanLevel,
      'deskripsi': (cleanDesc == null || cleanDesc.isEmpty) ? null : cleanDesc,
      'status_jabatan': statusJabatan.trim(),
    };

    final res = await _apiClient.post(ApiConfig.positionsUrl, body: body);
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? PositionModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<PositionModel>> updatePosition(
    int id, {
    String? kodeJabatan,
    String? namaJabatan,
    String? levelJabatan,
    bool includeLevelJabatan = false,
    String? deskripsi,
    bool includeDeskripsi = false,
    String? statusJabatan,
  }) async {
    final body = <String, dynamic>{};
    if (kodeJabatan != null) {
      body['kode_jabatan'] = kodeJabatan.trim();
    }
    if (namaJabatan != null) {
      body['nama_jabatan'] = namaJabatan.trim();
    }
    if (includeLevelJabatan || levelJabatan != null) {
      final cleanLevel = levelJabatan?.trim();
      body['level_jabatan'] = (cleanLevel == null || cleanLevel.isEmpty)
          ? null
          : cleanLevel;
    }
    if (includeDeskripsi || deskripsi != null) {
      final cleanDesc = deskripsi?.trim();
      body['deskripsi'] = (cleanDesc == null || cleanDesc.isEmpty)
          ? null
          : cleanDesc;
    }
    if (statusJabatan != null) {
      body['status_jabatan'] = statusJabatan.trim();
    }

    final res = await _apiClient.put(
      ApiConfig.positionDetailUrl(id),
      body: body,
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? PositionModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<void>> deletePosition(int id) async {
    final res = await _apiClient.delete(ApiConfig.positionDetailUrl(id));
    if (res.isSuccess) {
      return AdminActionResult.success(
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Map<String, dynamic>? _extractObject(ApiResponse res) {
    final map = res.jsonMap;
    if (map == null) return null;
    if (map['data'] is Map<String, dynamic>) {
      return map['data'] as Map<String, dynamic>;
    }
    return map;
  }

  AdminActionResult<T> _actionFailure<T>(ApiResponse res) {
    return AdminActionResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
      fieldErrors: res.fieldErrors,
    );
  }
}
