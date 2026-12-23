import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';
import '../../models/holiday_model.dart';
import '../../models/work_schedule_model.dart';
import '../token_storage_service.dart';
import 'admin_organization_service.dart';

/// Service CRUD khusus Admin untuk Kalender Hari Libur & Override Karyawan.
///
/// Endpoint terverifikasi (`HolidayController.php` & `EmployeeDayOffController.php`):
/// - `GET/POST /api/holidays` & `GET/PUT/DELETE /api/holidays/{id}`
/// - `GET/POST /api/employee-day-offs` & `GET/PUT/DELETE /api/employee-day-offs/{id}`
///
/// Tidak mengubah endpoint maupun service jadwal Karyawan (`ScheduleHolidayService`).
class AdminCalendarService {
  final ApiClient _apiClient;

  AdminCalendarService({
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
  // HOLIDAYS
  // =========================================================================

  /// Mengambil daftar hari libur dengan filter yang didukung backend saja:
  /// `tahun`, `bulan`, `status_libur`, `page`, `per_page`.
  Future<AdminListResult<HolidayModel>> fetchHolidays({
    int? tahun,
    int? bulan,
    String? statusLibur,
    int page = 1,
    int perPage = 31,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.clamp(1, 100).toString(),
    };
    if (tahun != null) query['tahun'] = tahun.toString();
    if (bulan != null) query['bulan'] = bulan.toString();
    if (statusLibur != null && statusLibur.trim().isNotEmpty) {
      query['status_libur'] = statusLibur.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.holidaysUrl,
      queryParameters: query,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(HolidayModel.fromJson)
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

  Future<AdminActionResult<HolidayModel>> fetchHolidayDetail(int id) async {
    final res = await _apiClient.get(ApiConfig.holidayDetailUrl(id));
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: HolidayModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<HolidayModel>> createHoliday({
    required String tanggal,
    required String namaLibur,
    String jenisLibur = 'Nasional',
    String berlakuUntuk = 'reguler',
    int? idDepartment,
    String statusLibur = 'Aktif',
    String? keterangan,
  }) async {
    final normalizedScope = berlakuUntuk.trim().toLowerCase();
    final cleanNote = keterangan?.trim();
    final body = <String, dynamic>{
      'tanggal': tanggal.trim(),
      'nama_libur': namaLibur.trim(),
      'jenis_libur': jenisLibur.trim(),
      'berlaku_untuk': normalizedScope,
      'id_department': normalizedScope == 'departemen' ? idDepartment : null,
      'status_libur': statusLibur.trim(),
      'keterangan': (cleanNote == null || cleanNote.isEmpty) ? null : cleanNote,
    };

    final res = await _apiClient.post(ApiConfig.holidaysUrl, body: body);
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? HolidayModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<HolidayModel>> updateHoliday(
    int id, {
    String? tanggal,
    String? namaLibur,
    String? jenisLibur,
    String? berlakuUntuk,
    int? idDepartment,
    bool includeIdDepartment = false,
    String? statusLibur,
    String? keterangan,
    bool includeKeterangan = false,
  }) async {
    final body = <String, dynamic>{};
    if (tanggal != null) body['tanggal'] = tanggal.trim();
    if (namaLibur != null) body['nama_libur'] = namaLibur.trim();
    if (jenisLibur != null) body['jenis_libur'] = jenisLibur.trim();
    if (berlakuUntuk != null) {
      final normalizedScope = berlakuUntuk.trim().toLowerCase();
      body['berlaku_untuk'] = normalizedScope;
      if (normalizedScope != 'departemen') {
        body['id_department'] = null;
      } else if (includeIdDepartment || idDepartment != null) {
        body['id_department'] = idDepartment;
      }
    } else if (includeIdDepartment || idDepartment != null) {
      body['id_department'] = idDepartment;
    }
    if (statusLibur != null) body['status_libur'] = statusLibur.trim();
    if (includeKeterangan || keterangan != null) {
      final cleanNote = keterangan?.trim();
      body['keterangan'] = (cleanNote == null || cleanNote.isEmpty)
          ? null
          : cleanNote;
    }

    final res = await _apiClient.put(
      ApiConfig.holidayDetailUrl(id),
      body: body,
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? HolidayModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<void>> deleteHoliday(int id) async {
    final res = await _apiClient.delete(ApiConfig.holidayDetailUrl(id));
    if (res.isSuccess) {
      return AdminActionResult.success(
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  // =========================================================================
  // EMPLOYEE DAY-OFFS (OVERRIDE KARYAWAN)
  // =========================================================================

  Future<AdminListResult<EmployeeDayOffModel>> fetchEmployeeDayOffs({
    int? idEmployee,
    String? tipeOverride,
    String? tanggalMulai,
    String? tanggalSelesai,
    int page = 1,
    int perPage = 15,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.clamp(1, 100).toString(),
    };
    if (idEmployee != null) query['id_employee'] = idEmployee.toString();
    if (tipeOverride != null && tipeOverride.trim().isNotEmpty) {
      query['tipe_override'] = tipeOverride.trim().toUpperCase();
    }
    if (tanggalMulai != null && tanggalMulai.trim().isNotEmpty) {
      query['tanggal_mulai'] = tanggalMulai.trim();
    }
    if (tanggalSelesai != null && tanggalSelesai.trim().isNotEmpty) {
      query['tanggal_selesai'] = tanggalSelesai.trim();
    }

    final res = await _apiClient.get(
      ApiConfig.employeeDayOffsUrl,
      queryParameters: query,
    );

    if (res.isSuccess) {
      final items = res
          .extractList()
          .whereType<Map<String, dynamic>>()
          .map(EmployeeDayOffModel.fromJson)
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

  Future<AdminActionResult<EmployeeDayOffModel>> fetchEmployeeDayOffDetail(
    int id,
  ) async {
    final res = await _apiClient.get(ApiConfig.employeeDayOffDetailUrl(id));
    if (res.isSuccess) {
      final map = _extractObject(res);
      if (map != null) {
        return AdminActionResult.success(
          data: EmployeeDayOffModel.fromJson(map),
          message: res.message,
          statusCode: res.statusCode,
        );
      }
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<EmployeeDayOffModel>> createEmployeeDayOff({
    required int idEmployee,
    required String tanggal,
    String tipeOverride = 'OFF',
    String? alasan,
  }) async {
    final cleanReason = alasan?.trim();
    final body = <String, dynamic>{
      'id_employee': idEmployee,
      'tanggal': tanggal.trim(),
      'tipe_override': tipeOverride.trim().toUpperCase(),
      'alasan': (cleanReason == null || cleanReason.isEmpty)
          ? null
          : cleanReason,
    };

    final res = await _apiClient.post(ApiConfig.employeeDayOffsUrl, body: body);
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? EmployeeDayOffModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  /// Memperbarui data hari libur / override karyawan.
  /// Sesuai kontrak `EmployeeDayOffController.php`, `id_employee` TIDAK dikirim pada UPDATE.
  Future<AdminActionResult<EmployeeDayOffModel>> updateEmployeeDayOff(
    int id, {
    String? tanggal,
    String? tipeOverride,
    String? alasan,
    bool includeAlasan = false,
  }) async {
    final body = <String, dynamic>{};
    if (tanggal != null) body['tanggal'] = tanggal.trim();
    if (tipeOverride != null) {
      body['tipe_override'] = tipeOverride.trim().toUpperCase();
    }
    if (includeAlasan || alasan != null) {
      final cleanReason = alasan?.trim();
      body['alasan'] = (cleanReason == null || cleanReason.isEmpty)
          ? null
          : cleanReason;
    }

    final res = await _apiClient.put(
      ApiConfig.employeeDayOffDetailUrl(id),
      body: body,
    );
    if (res.isSuccess) {
      final map = _extractObject(res);
      return AdminActionResult.success(
        data: map != null ? EmployeeDayOffModel.fromJson(map) : null,
        message: res.message,
        statusCode: res.statusCode,
      );
    }
    return _actionFailure(res);
  }

  Future<AdminActionResult<void>> deleteEmployeeDayOff(int id) async {
    final res = await _apiClient.delete(ApiConfig.employeeDayOffDetailUrl(id));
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
