import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../models/department_model.dart';
import '../models/employee_model.dart';
import 'token_storage_service.dart';

/// Hasil daftar master/direktori read-only untuk dropdown filter HR & Admin.
class DirectoryListResult<T> {
  final bool isSuccess;
  final List<T> items;
  final PaginatedMeta? meta;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const DirectoryListResult._({
    required this.isSuccess,
    this.items = const [],
    this.meta,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory DirectoryListResult.success({
    required List<T> items,
    PaginatedMeta? meta,
    String message = 'Data berhasil diambil.',
  }) {
    return DirectoryListResult._(
      isSuccess: true,
      items: items,
      meta: meta,
      message: message,
      statusCode: 200,
      errorType: ApiErrorType.none,
    );
  }

  factory DirectoryListResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return DirectoryListResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }
}

/// Service read-only direktori Departemen (`GET /api/departments`) & Karyawan (`GET /api/employees`)
/// untuk kebutuhan filter & pencarian HR (serta Admin), menggunakan `ApiClient` terpusat.
class HrDirectoryService {
  final ApiClient _apiClient;

  HrDirectoryService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Mengambil daftar departemen aktif untuk dropdown filter (`GET /api/departments`).
  Future<DirectoryListResult<DepartmentModel>> fetchDepartments({
    String? statusDepartemen,
    int page = 1,
    int perPage = 100,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.clamp(1, 100).toString(),
    };
    if (statusDepartemen != null && statusDepartemen.trim().isNotEmpty) {
      query['status_departemen'] = statusDepartemen.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.departmentsUrl,
      queryParameters: query,
    );
    if (!res.isSuccess) {
      return DirectoryListResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    final items = res
        .extractList()
        .whereType<Map<String, dynamic>>()
        .map(DepartmentModel.fromJson)
        .toList();

    return DirectoryListResult.success(
      items: items,
      meta: res.extractPaginationMeta(),
      message: res.message,
    );
  }

  /// Mengambil daftar karyawan (`GET /api/employees`) dengan dukungan filter `id_department`
  /// dan pencarian nama/kode (`search`) sesuai kontrak `EmployeeController@index`.
  Future<DirectoryListResult<EmployeeModel>> fetchEmployees({
    int? idDepartment,
    String? statusKaryawan,
    String? search,
    int page = 1,
    int perPage = 100,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.clamp(1, 100).toString(),
    };
    if (idDepartment != null && idDepartment > 0) {
      query['id_department'] = idDepartment.toString();
    }
    if (statusKaryawan != null && statusKaryawan.trim().isNotEmpty) {
      query['status_karyawan'] = statusKaryawan.trim();
    }
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.employeesUrl,
      queryParameters: query,
    );
    if (!res.isSuccess) {
      return DirectoryListResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    final items = res
        .extractList()
        .whereType<Map<String, dynamic>>()
        .map(EmployeeModel.fromJson)
        .toList();

    return DirectoryListResult.success(
      items: items,
      meta: res.extractPaginationMeta(),
      message: res.message,
    );
  }
}
