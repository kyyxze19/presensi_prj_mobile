import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';
import '../../models/admin_user_model.dart';
import '../token_storage_service.dart';
import 'admin_organization_service.dart';

/// Service CRUD & manajemen status akun pengguna khusus Admin (`/api/users`).
///
/// Endpoint terverifikasi (`UserController.php` — semua khusus role `admin`):
/// - `GET /api/users` (`role?`, `status_user?`, `search?`, `page`, `per_page`) — wrapped paginator
/// - `GET /api/users/{id}`
/// - `POST /api/users`
/// - `PUT /api/users/{id}` (`password` hanya dikirim bila tidak kosong)
/// - `PATCH /api/users/{id}/status` (`{ status_user: 'Aktif' | 'Tidak Aktif' }`)
/// - `DELETE /api/users/{id}`
class AdminUserService {
  final ApiClient _apiClient;

  AdminUserService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Memeriksa apakah error HTTP 422 pada DELETE akun berasal dari relasi
  /// (bukan proteksi akun sendiri) berdasarkan pesan backend.
  static bool isRelationDeleteConstraint(AdminActionResult<void> res) {
    if (!res.isValidationError) return false;
    final lower = res.message.toLowerCase();
    return lower.contains('direferensikan') ||
        lower.contains('relasi') ||
        lower.contains('nonaktifkan akun');
  }

  Future<AdminListResult<AdminUserModel>> fetchUsers({
    String? role,
    String? statusUser,
    String? search,
    int page = 1,
    int perPage = 15,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.toString(),
    };
    if (role != null && role.trim().isNotEmpty) {
      query['role'] = role.trim().toLowerCase();
    }
    if (statusUser != null && statusUser.trim().isNotEmpty) {
      query['status_user'] = statusUser.trim();
    }
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.usersUrl,
      queryParameters: query,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(AdminUserModel.fromJson)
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

  Future<AdminActionResult<AdminUserModel>> fetchUserDetail(int id) async {
    final res = await _apiClient.get(ApiConfig.userDetailUrl(id));
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: AdminUserModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<AdminUserModel>> createUser({
    required String username,
    required String password,
    required String role,
    int? idEmployee,
    String statusUser = 'Aktif',
  }) async {
    final normalizedRole = role.trim().toLowerCase();
    final body = <String, dynamic>{
      'username': username.trim(),
      'password': password,
      'role': normalizedRole,
      'id_employee': idEmployee,
      'status_user': statusUser.trim(),
    };

    final res = await _apiClient.post(ApiConfig.usersUrl, body: body);
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? AdminUserModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<AdminUserModel>> updateUser(
    int id, {
    String? username,
    String? password,
    String? role,
    int? idEmployee,
    bool includeIdEmployee = false,
    String? statusUser,
  }) async {
    final body = <String, dynamic>{};
    if (username != null) {
      body['username'] = username.trim();
    }
    // JANGAN mengirim field password apabila Admin tidak ingin mengganti password.
    if (password != null && password.isNotEmpty) {
      body['password'] = password;
    }
    if (role != null) {
      body['role'] = role.trim().toLowerCase();
    }
    if (includeIdEmployee || idEmployee != null) {
      body['id_employee'] = idEmployee;
    }
    if (statusUser != null) {
      body['status_user'] = statusUser.trim();
    }

    final res = await _apiClient.put(ApiConfig.userDetailUrl(id), body: body);
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? AdminUserModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<AdminUserModel>> updateUserStatus(
    int id, {
    required String statusUser,
  }) async {
    final res = await _apiClient.patch(
      ApiConfig.userStatusUrl(id),
      body: {'status_user': statusUser.trim()},
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? AdminUserModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<void>> deleteUser(int id) async {
    final res = await _apiClient.delete(ApiConfig.userDetailUrl(id));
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
