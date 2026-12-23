import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';
import '../../models/employee_work_schedule_model.dart';
import '../../models/work_schedule_model.dart';
import '../token_storage_service.dart';
import 'admin_organization_service.dart';

/// Service CRUD khusus Admin untuk Jadwal Kerja & Penempatan Jadwal Karyawan.
///
/// Endpoint terverifikasi (`WorkScheduleController.php` & `EmployeeWorkScheduleController.php`):
/// - `GET/POST /api/work-schedules` & `GET/PUT/DELETE /api/work-schedules/{id}`
/// - `GET/POST /api/employee-work-schedules` & `GET/PUT/DELETE /api/employee-work-schedules/{id}`
///
/// Tidak mengubah endpoint `/api/my-schedule` milik Karyawan.
class AdminScheduleService {
  final ApiClient _apiClient;

  AdminScheduleService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Memeriksa apakah HTTP 422 pada DELETE jadwal kerja disebabkan jadwal
  /// masih ditugaskan kepada karyawan (berdasarkan pesan aktual backend).
  static bool isScheduleDeleteConstraint(AdminActionResult<void> res) {
    if (!res.isValidationError) return false;
    final lower = res.message.toLowerCase();
    return lower.contains('ditugaskan') ||
        lower.contains('karyawan') ||
        lower.contains('digunakan') ||
        lower.contains('relasi');
  }

  // =========================================================================
  // WORK SCHEDULES
  // =========================================================================

  Future<AdminListResult<WorkScheduleModel>> fetchWorkSchedules({
    String? tipeJadwal,
    String? statusJadwal,
    int page = 1,
    int perPage = 15,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.toString(),
    };
    if (tipeJadwal != null && tipeJadwal.trim().isNotEmpty) {
      query['tipe_jadwal'] = tipeJadwal.trim().toLowerCase();
    }
    if (statusJadwal != null && statusJadwal.trim().isNotEmpty) {
      query['status_jadwal'] = statusJadwal.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.workSchedulesUrl,
      queryParameters: query,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(WorkScheduleModel.fromJson)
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

  Future<AdminActionResult<WorkScheduleModel>> fetchWorkScheduleDetail(
    int id,
  ) async {
    final res = await _apiClient.get(ApiConfig.workScheduleDetailUrl(id));
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: WorkScheduleModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<WorkScheduleModel>> createWorkSchedule({
    required String namaJadwal,
    String tipeJadwal = 'reguler',
    required String jamMasuk,
    required String jamPulang,
    required int toleransiMenit,
    required List<String> hariKerja,
    String statusJadwal = 'Aktif',
  }) async {
    final body = <String, dynamic>{
      'nama_jadwal': namaJadwal.trim(),
      'tipe_jadwal': tipeJadwal.trim().toLowerCase(),
      'jam_masuk': jamMasuk.trim(),
      'jam_pulang': jamPulang.trim(),
      'toleransi_menit': toleransiMenit,
      'hari_kerja': hariKerja,
      'status_jadwal': statusJadwal.trim(),
    };

    final res = await _apiClient.post(ApiConfig.workSchedulesUrl, body: body);
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? WorkScheduleModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<WorkScheduleModel>> updateWorkSchedule(
    int id, {
    String? namaJadwal,
    String? tipeJadwal,
    String? jamMasuk,
    String? jamPulang,
    int? toleransiMenit,
    List<String>? hariKerja,
    String? statusJadwal,
  }) async {
    final body = <String, dynamic>{};
    if (namaJadwal != null) body['nama_jadwal'] = namaJadwal.trim();
    if (tipeJadwal != null) {
      body['tipe_jadwal'] = tipeJadwal.trim().toLowerCase();
    }
    if (jamMasuk != null) body['jam_masuk'] = jamMasuk.trim();
    if (jamPulang != null) body['jam_pulang'] = jamPulang.trim();
    if (toleransiMenit != null) body['toleransi_menit'] = toleransiMenit;
    if (hariKerja != null) body['hari_kerja'] = hariKerja;
    if (statusJadwal != null) body['status_jadwal'] = statusJadwal.trim();

    final res = await _apiClient.put(
      ApiConfig.workScheduleDetailUrl(id),
      body: body,
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? WorkScheduleModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<void>> deleteWorkSchedule(int id) async {
    final res = await _apiClient.delete(ApiConfig.workScheduleDetailUrl(id));
    if (res.isSuccess) {
      return AdminActionResult.success(
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  // =========================================================================
  // EMPLOYEE WORK SCHEDULES
  // =========================================================================

  Future<AdminListResult<EmployeeWorkScheduleModel>>
  fetchEmployeeWorkSchedules({
    int? idEmployee,
    int? idSchedule,
    int page = 1,
    int perPage = 15,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.toString(),
    };
    if (idEmployee != null) query['id_employee'] = idEmployee.toString();
    if (idSchedule != null) query['id_schedule'] = idSchedule.toString();

    final res = await _apiClient.get(
      ApiConfig.employeeWorkSchedulesUrl,
      queryParameters: query,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(EmployeeWorkScheduleModel.fromJson)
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

  Future<AdminActionResult<EmployeeWorkScheduleModel>>
  fetchEmployeeWorkScheduleDetail(int id) async {
    final res = await _apiClient.get(
      ApiConfig.employeeWorkScheduleDetailUrl(id),
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: EmployeeWorkScheduleModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<EmployeeWorkScheduleModel>>
  createEmployeeWorkSchedule({
    required int idEmployee,
    required int idSchedule,
    required String berlakuMulai,
    String? berlakuSampai,
  }) async {
    final cleanEnd = berlakuSampai?.trim();
    final body = <String, dynamic>{
      'id_employee': idEmployee,
      'id_schedule': idSchedule,
      'berlaku_mulai': berlakuMulai.trim(),
      'berlaku_sampai': (cleanEnd == null || cleanEnd.isEmpty)
          ? null
          : cleanEnd,
    };

    final res = await _apiClient.post(
      ApiConfig.employeeWorkSchedulesUrl,
      body: body,
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? EmployeeWorkScheduleModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  /// Memperbarui penempatan jadwal karyawan.
  /// Sesuai kontrak backend, `id_employee` TIDAK dikirim pada endpoint UPDATE.
  Future<AdminActionResult<EmployeeWorkScheduleModel>>
  updateEmployeeWorkSchedule(
    int id, {
    int? idSchedule,
    String? berlakuMulai,
    String? berlakuSampai,
    bool includeBerlakuSampai = false,
  }) async {
    final body = <String, dynamic>{};
    if (idSchedule != null) body['id_schedule'] = idSchedule;
    if (berlakuMulai != null) body['berlaku_mulai'] = berlakuMulai.trim();
    if (includeBerlakuSampai || berlakuSampai != null) {
      final cleanEnd = berlakuSampai?.trim();
      body['berlaku_sampai'] = (cleanEnd == null || cleanEnd.isEmpty)
          ? null
          : cleanEnd;
    }

    final res = await _apiClient.put(
      ApiConfig.employeeWorkScheduleDetailUrl(id),
      body: body,
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? EmployeeWorkScheduleModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<void>> deleteEmployeeWorkSchedule(int id) async {
    final res = await _apiClient.delete(
      ApiConfig.employeeWorkScheduleDetailUrl(id),
    );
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
