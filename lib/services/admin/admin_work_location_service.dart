import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';
import '../../models/work_location_model.dart';
import '../token_storage_service.dart';
import 'admin_organization_service.dart';

/// Service CRUD khusus Admin untuk Master Data Lokasi Kerja (`/api/work-locations`).
///
/// Endpoint terverifikasi (`WorkLocationController.php`):
/// - `GET /api/work-locations?include_inactive=1` (non-paginated, tanpa `search`/`status_lokasi`)
/// - `GET /api/work-locations/{id}`
/// - `POST /api/work-locations` (Khusus Admin)
/// - `PUT /api/work-locations/{id}` (Khusus Admin; dipakai juga untuk aktivasi/nonaktif)
/// - `DELETE /api/work-locations/{id}` (Khusus Admin)
///
/// Tidak menduplikasi layanan GPS presensi karyawan (`AttendanceService`/`LocationService`).
class AdminWorkLocationService {
  final ApiClient _apiClient;

  AdminWorkLocationService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Memeriksa apakah HTTP 422 pada DELETE lokasi benar-benar disebabkan
  /// relasi dengan data presensi (bukan error validasi lain).
  static bool isRelationDeleteConstraint(AdminActionResult<void> res) {
    if (!res.isValidationError) return false;
    final lower = res.message.toLowerCase();
    return lower.contains('presensi') ||
        lower.contains('digunakan') ||
        lower.contains('relasi') ||
        lower.contains('tidak aktif') ||
        lower.contains('nonaktif');
  }

  Future<AdminListResult<WorkLocationModel>> fetchWorkLocations({
    bool includeInactive = true,
  }) async {
    final query = <String, String>{};
    if (includeInactive) {
      query['include_inactive'] = '1';
    }

    final res = await _apiClient.get(
      ApiConfig.workLocationsUrl,
      queryParameters: query.isEmpty ? null : query,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(WorkLocationModel.fromJson)
          .toList();
      return AdminListResult.success(
        items: items,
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

  Future<AdminActionResult<WorkLocationModel>> fetchWorkLocationDetail(
    int id,
  ) async {
    final res = await _apiClient.get(ApiConfig.workLocationDetailUrl(id));
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: WorkLocationModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<WorkLocationModel>> createWorkLocation({
    required String namaLokasi,
    String? alamat,
    required double latitude,
    required double longitude,
    required int radiusMeter,
    String statusLokasi = 'Aktif',
  }) async {
    final cleanAlamat = alamat?.trim();
    final body = <String, dynamic>{
      'nama_lokasi': namaLokasi.trim(),
      'alamat': (cleanAlamat == null || cleanAlamat.isEmpty)
          ? null
          : cleanAlamat,
      'latitude': latitude,
      'longitude': longitude,
      'radius_meter': radiusMeter,
      'status_lokasi': statusLokasi.trim(),
    };

    final res = await _apiClient.post(ApiConfig.workLocationsUrl, body: body);
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? WorkLocationModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<WorkLocationModel>> updateWorkLocation(
    int id, {
    String? namaLokasi,
    String? alamat,
    bool includeAlamat = false,
    double? latitude,
    double? longitude,
    int? radiusMeter,
    String? statusLokasi,
  }) async {
    final body = <String, dynamic>{};
    if (namaLokasi != null) {
      body['nama_lokasi'] = namaLokasi.trim();
    }
    if (includeAlamat || alamat != null) {
      final cleanAlamat = alamat?.trim();
      body['alamat'] = (cleanAlamat == null || cleanAlamat.isEmpty)
          ? null
          : cleanAlamat;
    }
    if (latitude != null) {
      body['latitude'] = latitude;
    }
    if (longitude != null) {
      body['longitude'] = longitude;
    }
    if (radiusMeter != null) {
      body['radius_meter'] = radiusMeter;
    }
    if (statusLokasi != null) {
      body['status_lokasi'] = statusLokasi.trim();
    }

    final res = await _apiClient.put(
      ApiConfig.workLocationDetailUrl(id),
      body: body,
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? WorkLocationModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  /// Mengubah status lokasi (`Aktif` / `Tidak Aktif`) melalui `PUT /api/work-locations/{id}`.
  Future<AdminActionResult<WorkLocationModel>> updateWorkLocationStatus(
    int id, {
    required String statusLokasi,
  }) {
    return updateWorkLocation(id, statusLokasi: statusLokasi);
  }

  Future<AdminActionResult<void>> deleteWorkLocation(int id) async {
    final res = await _apiClient.delete(ApiConfig.workLocationDetailUrl(id));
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
