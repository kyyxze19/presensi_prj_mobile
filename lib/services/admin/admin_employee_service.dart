import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';
import '../../models/employee_model.dart';
import '../token_storage_service.dart';
import 'admin_organization_service.dart';

/// Service CRUD khusus Admin untuk Master Data Karyawan (`/api/employees`).
///
/// Endpoint terverifikasi (`EmployeeController.php`):
/// - `GET /api/employees` (`id_department?`, `id_position?`, `status_karyawan?`, `search?`, `page`, `per_page`)
///   — Menggunakan **root paginator**: `{ current_page, last_page, total, data: [...] }`.
/// - `GET /api/employees/{employee}` (mengembalikan relasi `department`, `position`, `user`)
/// - `POST /api/employees`
/// - `PUT /api/employees/{employee}`
/// - `DELETE /api/employees/{employee}`
class AdminEmployeeService {
  final ApiClient _apiClient;

  AdminEmployeeService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Memeriksa apakah error HTTP 422 pada DELETE karyawan benar-benar berasal
  /// dari kendala relasi/riwayat (bukan validasi lain) berdasarkan pesan backend.
  static bool isRelationDeleteConstraint(AdminActionResult<void> res) {
    if (!res.isValidationError) return false;
    final lower = res.message.toLowerCase();
    return lower.contains('riwayat') ||
        lower.contains('relasi') ||
        lower.contains('digunakan') ||
        lower.contains('tidak aktif') ||
        lower.contains('nonaktif') ||
        lower.contains('rekapitulasi');
  }

  Future<AdminListResult<EmployeeModel>> fetchEmployees({
    int? idDepartment,
    int? idPosition,
    String? statusKaryawan,
    String? search,
    int page = 1,
    int perPage = 10,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.toString(),
    };
    if (idDepartment != null) {
      query['id_department'] = idDepartment.toString();
    }
    if (idPosition != null) {
      query['id_position'] = idPosition.toString();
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

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(EmployeeModel.fromJson)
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

  Future<AdminActionResult<EmployeeModel>> fetchEmployeeDetail(int id) async {
    final res = await _apiClient.get(ApiConfig.employeeDetailUrl(id));
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: EmployeeModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<EmployeeModel>> createEmployee({
    required String employeeCode,
    required String namaKaryawan,
    String? jenisKelamin,
    String? alamat,
    String? noTelepon,
    String? unitKerja,
    int? idDepartment,
    int? idPosition,
    String? tanggalMasuk,
    String statusKaryawan = 'Aktif',
  }) async {
    String? nullIfEmpty(String? v) {
      final t = v?.trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    final body = <String, dynamic>{
      'employee_code': employeeCode.trim(),
      'nama_karyawan': namaKaryawan.trim(),
      'jenis_kelamin': nullIfEmpty(jenisKelamin),
      'alamat': nullIfEmpty(alamat),
      'no_telepon': nullIfEmpty(noTelepon),
      // Jika id_department dipilih, biarkan unit_kerja null agar backend auto-sinkronisasi
      // dari Department.nama_departemen tanpa konflik.
      'unit_kerja': idDepartment != null ? null : nullIfEmpty(unitKerja),
      'id_department': idDepartment,
      'id_position': idPosition,
      'tanggal_masuk': nullIfEmpty(tanggalMasuk),
      'status_karyawan': statusKaryawan.trim(),
    };

    final res = await _apiClient.post(ApiConfig.employeesUrl, body: body);
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? EmployeeModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<EmployeeModel>> updateEmployee(
    int id, {
    String? employeeCode,
    String? namaKaryawan,
    String? jenisKelamin,
    bool includeJenisKelamin = false,
    String? alamat,
    bool includeAlamat = false,
    String? noTelepon,
    bool includeNoTelepon = false,
    String? unitKerja,
    bool includeUnitKerja = false,
    int? idDepartment,
    bool includeIdDepartment = false,
    int? idPosition,
    bool includeIdPosition = false,
    String? tanggalMasuk,
    bool includeTanggalMasuk = false,
    String? statusKaryawan,
  }) async {
    String? nullIfEmpty(String? v) {
      final t = v?.trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    final body = <String, dynamic>{};
    if (employeeCode != null) {
      body['employee_code'] = employeeCode.trim();
    }
    if (namaKaryawan != null) {
      body['nama_karyawan'] = namaKaryawan.trim();
    }
    if (includeJenisKelamin || jenisKelamin != null) {
      body['jenis_kelamin'] = nullIfEmpty(jenisKelamin);
    }
    if (includeAlamat || alamat != null) {
      body['alamat'] = nullIfEmpty(alamat);
    }
    if (includeNoTelepon || noTelepon != null) {
      body['no_telepon'] = nullIfEmpty(noTelepon);
    }
    if (includeIdDepartment || idDepartment != null) {
      body['id_department'] = idDepartment;
    }
    if (includeIdPosition || idPosition != null) {
      body['id_position'] = idPosition;
    }
    // Sesuai EmployeeController@update: bila id_department diisi dan `unit_kerja`
    // tidak dikirim, backend otomatis mengisi unit_kerja dari nama departemen.
    if (idDepartment == null && (includeUnitKerja || unitKerja != null)) {
      body['unit_kerja'] = nullIfEmpty(unitKerja);
    }
    if (includeTanggalMasuk || tanggalMasuk != null) {
      body['tanggal_masuk'] = nullIfEmpty(tanggalMasuk);
    }
    if (statusKaryawan != null) {
      body['status_karyawan'] = statusKaryawan.trim();
    }

    final res = await _apiClient.put(
      ApiConfig.employeeDetailUrl(id),
      body: body,
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? EmployeeModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<void>> deleteEmployee(int id) async {
    final res = await _apiClient.delete(ApiConfig.employeeDetailUrl(id));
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
