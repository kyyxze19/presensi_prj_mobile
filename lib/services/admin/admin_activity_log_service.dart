import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';
import '../../models/activity_log_model.dart';
import '../token_storage_service.dart';
import 'admin_organization_service.dart';

/// Service READ-ONLY khusus Admin untuk memantau Activity Logs (Audit Trail).
///
/// Endpoint terverifikasi (`ActivityLogController.php`):
/// - `GET /api/activity-logs`
/// - `GET /api/activity-logs/{id}`
///
/// Sengaja TIDAK menyediakan metode POST, PUT, PATCH, DELETE, maupun export.
class AdminActivityLogService {
  final ApiClient _apiClient;

  AdminActivityLogService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Mengambil daftar activity log dengan filter yang didukung backend:
  /// `modul`, `aksi`, `id_user`, `role`, `tanggal_mulai`, `tanggal_selesai`,
  /// `page`, `per_page`.
  Future<AdminListResult<ActivityLogModel>> fetchActivityLogs({
    String? modul,
    String? aksi,
    int? idUser,
    String? role,
    String? tanggalMulai,
    String? tanggalSelesai,
    int page = 1,
    int perPage = 20,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.clamp(1, 100).toString(),
    };
    if (modul != null && modul.trim().isNotEmpty) {
      query['modul'] = modul.trim();
    }
    if (aksi != null && aksi.trim().isNotEmpty) {
      query['aksi'] = aksi.trim();
    }
    if (idUser != null && idUser > 0) {
      query['id_user'] = idUser.toString();
    }
    if (role != null && role.trim().isNotEmpty) {
      query['role'] = role.trim().toLowerCase();
    }
    if (tanggalMulai != null && tanggalMulai.trim().isNotEmpty) {
      query['tanggal_mulai'] = tanggalMulai.trim();
    }
    if (tanggalSelesai != null && tanggalSelesai.trim().isNotEmpty) {
      query['tanggal_selesai'] = tanggalSelesai.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.activityLogsUrl,
      queryParameters: query,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(ActivityLogModel.fromJson)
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

  /// Mengambil detail 1 entri activity log (`GET /api/activity-logs/{id}`).
  Future<AdminActionResult<ActivityLogModel>> fetchActivityLogDetail(
    int id,
  ) async {
    final res = await _apiClient.get(ApiConfig.activityLogDetailUrl(id));
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: ActivityLogModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return AdminActionResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
      fieldErrors: res.fieldErrors,
    );
  }

  Map<String, dynamic>? _extractObject(ApiResponse res) {
    final map = res.jsonMap;
    if (map == null) return null;
    if (map['data'] is Map<String, dynamic>) {
      return map['data'] as Map<String, dynamic>;
    }
    return map;
  }
}
