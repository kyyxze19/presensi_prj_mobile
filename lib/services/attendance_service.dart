import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../models/attendance_model.dart';
import '../models/work_location_model.dart';
import 'token_storage_service.dart';

/// Hasil operasi fetch data presensi / lokasi agar tidak terjadi silent failure.
class AttendanceFetchResult<T> {
  final bool isSuccess;
  final T? data;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const AttendanceFetchResult._({
    required this.isSuccess,
    this.data,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory AttendanceFetchResult.success(
    T? data, {
    String message = 'Berhasil.',
  }) {
    return AttendanceFetchResult._(
      isSuccess: true,
      data: data,
      message: message,
      statusCode: 200,
      errorType: ApiErrorType.none,
    );
  }

  factory AttendanceFetchResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return AttendanceFetchResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }
}

/// Hasil daftar riwayat presensi harian (`GET /api/attendances`) beserta metadata pagination.
class AttendanceHistoryResult {
  final bool isSuccess;
  final List<AttendanceModel> items;
  final PaginatedMeta? meta;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const AttendanceHistoryResult._({
    required this.isSuccess,
    this.items = const [],
    this.meta,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory AttendanceHistoryResult.success({
    required List<AttendanceModel> items,
    PaginatedMeta? meta,
    String message = 'Riwayat presensi berhasil dimuat.',
  }) {
    return AttendanceHistoryResult._(
      isSuccess: true,
      items: items,
      meta: meta,
      message: message,
      statusCode: 200,
      errorType: ApiErrorType.none,
    );
  }

  factory AttendanceHistoryResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return AttendanceHistoryResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }
}

/// Hasil validasi geofence lokasi kerja
class LocationValidationResult {
  final bool isSuccess;
  final bool dalamRadius;
  final double jarakMeter;
  final int radiusMeter;
  final String namaLokasi;
  final String message;
  final int? statusCode;

  const LocationValidationResult({
    required this.isSuccess,
    required this.dalamRadius,
    required this.jarakMeter,
    required this.radiusMeter,
    required this.namaLokasi,
    required this.message,
    this.statusCode,
  });

  factory LocationValidationResult.failure(String message, {int? statusCode}) {
    return LocationValidationResult(
      isSuccess: false,
      dalamRadius: false,
      jarakMeter: 0.0,
      radiusMeter: 0,
      namaLokasi: '',
      message: message,
      statusCode: statusCode,
    );
  }
}

/// Hasil proses presensi masuk ke backend
class CheckInResult {
  final bool isSuccess;
  final String message;
  final AttendanceModel? attendance;
  final double? jarakMeter;
  final int? radiusMeter;
  final int? statusCode;

  const CheckInResult._({
    required this.isSuccess,
    required this.message,
    this.attendance,
    this.jarakMeter,
    this.radiusMeter,
    this.statusCode,
  });

  factory CheckInResult.success({
    required String message,
    required AttendanceModel attendance,
    double? jarakMeter,
    int? radiusMeter,
    int? statusCode,
  }) {
    return CheckInResult._(
      isSuccess: true,
      message: message,
      attendance: attendance,
      jarakMeter: jarakMeter,
      radiusMeter: radiusMeter,
      statusCode: statusCode,
    );
  }

  factory CheckInResult.failure(String message, {int? statusCode}) {
    return CheckInResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
    );
  }
}

/// Hasil proses presensi pulang ke backend
class CheckOutResult {
  final bool isSuccess;
  final String message;
  final AttendanceModel? attendance;
  final double? durasiJamKerja;
  final String? formattedDurasi;
  final double? jarakMeter;
  final int? radiusMeter;
  final int? statusCode;

  const CheckOutResult._({
    required this.isSuccess,
    required this.message,
    this.attendance,
    this.durasiJamKerja,
    this.formattedDurasi,
    this.jarakMeter,
    this.radiusMeter,
    this.statusCode,
  });

  factory CheckOutResult.success({
    required String message,
    required AttendanceModel attendance,
    double? durasiJamKerja,
    String? formattedDurasi,
    double? jarakMeter,
    int? radiusMeter,
    int? statusCode,
  }) {
    return CheckOutResult._(
      isSuccess: true,
      message: message,
      attendance: attendance,
      durasiJamKerja: durasiJamKerja,
      formattedDurasi: formattedDurasi,
      jarakMeter: jarakMeter,
      radiusMeter: radiusMeter,
      statusCode: statusCode,
    );
  }

  factory CheckOutResult.failure(String message, {int? statusCode}) {
    return CheckOutResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
    );
  }
}

/// Service untuk menangani data lokasi kantor dan proses presensi masuk/pulang
class AttendanceService {
  final ApiClient _apiClient;
  String? _lastLocationError;
  String? _lastAttendanceError;
  List<WorkLocationModel> _activeWorkLocations = const [];

  String? get lastLocationError => _lastLocationError;
  String? get lastAttendanceError => _lastAttendanceError;
  List<WorkLocationModel> get activeWorkLocations => _activeWorkLocations;

  AttendanceService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Mengambil seluruh lokasi kerja aktif dari backend Laravel (`GET /api/work-locations`).
  /// Memfilter hanya lokasi berstatus `Aktif` dan menyimpan cache daftar lokasi aktif.
  Future<AttendanceFetchResult<List<WorkLocationModel>>>
  fetchActiveWorkLocationsResult() async {
    final res = await _apiClient.get(ApiConfig.workLocationsUrl);
    if (!res.isSuccess) {
      _lastLocationError = res.message;
      return AttendanceFetchResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    _lastLocationError = null;
    final allLocations = res
        .extractList()
        .whereType<Map<String, dynamic>>()
        .map(WorkLocationModel.fromJson)
        .where((loc) => loc.statusLokasi.trim().toLowerCase() == 'aktif')
        .toList();

    _activeWorkLocations = allLocations;

    if (allLocations.isEmpty) {
      return AttendanceFetchResult.success(
        const [],
        message: 'Belum ada lokasi kerja aktif terdaftar di server.',
      );
    }

    return AttendanceFetchResult.success(allLocations);
  }

  /// Mengambil daftar seluruh lokasi kerja aktif (memudahkan pemilihan multi-lokasi kantor).
  Future<List<WorkLocationModel>> fetchActiveWorkLocations() async {
    final result = await fetchActiveWorkLocationsResult();
    return result.data ?? const [];
  }

  /// Mengambil lokasi kerja aktif pertama beserta status error (menghindari silent failure).
  /// Endpoint: GET /api/work-locations
  Future<AttendanceFetchResult<WorkLocationModel>>
  fetchActiveWorkLocationResult() async {
    final res = await fetchActiveWorkLocationsResult();
    if (!res.isSuccess) {
      return AttendanceFetchResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    final list = res.data ?? const [];
    if (list.isNotEmpty) {
      return AttendanceFetchResult.success(list.first);
    }

    return AttendanceFetchResult.success(null, message: res.message);
  }

  /// Wrapper kompatibel untuk caller/test lama.
  Future<WorkLocationModel?> fetchActiveWorkLocation() async {
    final result = await fetchActiveWorkLocationResult();
    return result.data;
  }

  /// Memvalidasi koordinat perangkat terhadap radius geofence kantor
  /// Endpoint: POST /api/locations/validate
  Future<LocationValidationResult> validateLocation({
    required int idLocation,
    required double latitude,
    required double longitude,
  }) async {
    final res = await _apiClient.post(
      ApiConfig.validateLocationUrl,
      body: {
        'id_location': idLocation,
        'latitude': latitude,
        'longitude': longitude,
      },
    );

    if (res.isSuccess && res.jsonMap != null) {
      final decoded = res.jsonMap!;
      final jarak = decoded['jarak_meter'] is num
          ? (decoded['jarak_meter'] as num).toDouble()
          : double.tryParse(decoded['jarak_meter']?.toString() ?? '0.0') ?? 0.0;
      final radius = decoded['radius_meter'] is int
          ? decoded['radius_meter'] as int
          : int.tryParse(decoded['radius_meter']?.toString() ?? '100') ?? 100;
      final dalamRadius = decoded['dalam_radius'] == true;
      final namaLokasi = decoded['nama_lokasi']?.toString() ?? 'Kantor';
      final msg = decoded['message']?.toString() ?? '';

      return LocationValidationResult(
        isSuccess: true,
        dalamRadius: dalamRadius,
        jarakMeter: jarak,
        radiusMeter: radius,
        namaLokasi: namaLokasi,
        message: msg,
        statusCode: res.statusCode,
      );
    }

    return LocationValidationResult.failure(
      res.message,
      statusCode: res.statusCode,
    );
  }

  /// Mengirim presensi masuk ke backend Laravel
  /// Endpoint: POST /api/attendances/check-in (Khusus role: karyawan)
  Future<CheckInResult> submitCheckIn({
    required int idLocation,
    required double latitude,
    required double longitude,
  }) async {
    final res = await _apiClient.post(
      ApiConfig.checkInUrl,
      body: {
        'id_location': idLocation,
        'latitude': latitude,
        'longitude': longitude,
      },
    );

    if (res.isSuccess && res.jsonMap != null) {
      final decoded = res.jsonMap!;
      final attendanceData = decoded['data'] as Map<String, dynamic>?;
      if (attendanceData == null) {
        return CheckInResult.failure(
          'Respons server berhasil namun data presensi kosong.',
          statusCode: res.statusCode,
        );
      }

      final attendance = AttendanceModel.fromJson(attendanceData);
      final jarak = decoded['jarak_meter'] is num
          ? (decoded['jarak_meter'] as num).toDouble()
          : null;
      final radius = decoded['radius_meter'] is int
          ? decoded['radius_meter'] as int
          : null;

      return CheckInResult.success(
        message: res.message,
        attendance: attendance,
        jarakMeter: jarak,
        radiusMeter: radius,
        statusCode: res.statusCode,
      );
    }

    return CheckInResult.failure(res.message, statusCode: res.statusCode);
  }

  /// Mengirim presensi pulang ke backend Laravel
  /// Endpoint: POST /api/attendances/check-out (Khusus role: karyawan)
  Future<CheckOutResult> submitCheckOut({
    required int idLocation,
    required double latitude,
    required double longitude,
  }) async {
    final res = await _apiClient.post(
      ApiConfig.checkOutUrl,
      body: {
        'id_location': idLocation,
        'latitude': latitude,
        'longitude': longitude,
      },
    );

    if (res.isSuccess && res.jsonMap != null) {
      final decoded = res.jsonMap!;
      final attendanceData = decoded['data'] as Map<String, dynamic>?;
      if (attendanceData == null) {
        return CheckOutResult.failure(
          'Respons server berhasil namun data presensi kosong.',
          statusCode: res.statusCode,
        );
      }

      final attendance = AttendanceModel.fromJson(attendanceData);
      final durasi = decoded['durasi_jam_kerja'] is num
          ? (decoded['durasi_jam_kerja'] as num).toDouble()
          : double.tryParse(decoded['durasi_jam_kerja']?.toString() ?? '');
      final formattedDurasi = decoded['formatted_durasi']?.toString();
      final jarak = decoded['jarak_meter'] is num
          ? (decoded['jarak_meter'] as num).toDouble()
          : null;
      final radius = decoded['radius_meter'] is int
          ? decoded['radius_meter'] as int
          : null;

      return CheckOutResult.success(
        message: res.message,
        attendance: attendance,
        durasiJamKerja: durasi,
        formattedDurasi: formattedDurasi,
        jarakMeter: jarak,
        radiusMeter: radius,
        statusCode: res.statusCode,
      );
    }

    return CheckOutResult.failure(res.message, statusCode: res.statusCode);
  }

  /// Mengambil data presensi hari ini beserta status error (menghindari silent failure).
  /// Endpoint: GET /api/attendances/today
  Future<AttendanceFetchResult<AttendanceModel>>
  fetchTodayAttendanceResult() async {
    final res = await _apiClient.get(ApiConfig.todayAttendanceUrl);
    if (!res.isSuccess) {
      _lastAttendanceError = res.message;
      return AttendanceFetchResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    _lastAttendanceError = null;
    final decoded = res.jsonMap;
    if (decoded != null && decoded['has_attendance'] == true) {
      final data = decoded['data'] as Map<String, dynamic>?;
      if (data != null) {
        return AttendanceFetchResult.success(AttendanceModel.fromJson(data));
      }
    }

    return AttendanceFetchResult.success(null);
  }

  /// Wrapper kompatibel untuk caller/test lama.
  Future<AttendanceModel?> fetchTodayAttendance() async {
    final result = await fetchTodayAttendanceResult();
    return result.data;
  }

  /// Mengambil daftar riwayat presensi harian (`GET /api/attendances`).
  ///
  /// Kontrak parameter query backend (`AttendanceController@index`):
  /// - `tanggal_mulai` (`YYYY-MM-DD`) & `tanggal_selesai` (`YYYY-MM-DD`)
  ///   (dapat diisi langsung atau dihitung otomatis dari `bulan` & `tahun`)
  /// - `status_kehadiran` (`Hadir`|`Terlambat`|`Izin`|`Sakit`|`Alpha`)
  /// - `id_department` (khusus Admin & HR)
  /// - `id_employee` (khusus Admin & HR)
  /// - `page`, `per_page` (`1..100`)
  Future<AttendanceHistoryResult> fetchAttendanceHistory({
    int? bulan,
    int? tahun,
    String? tanggalMulai,
    String? tanggalSelesai,
    String? statusKehadiran,
    int? idDepartment,
    int? idEmployee,
    int page = 1,
    int perPage = 15,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.clamp(1, 100).toString(),
    };

    if (tanggalMulai != null && tanggalMulai.trim().isNotEmpty) {
      query['tanggal_mulai'] = tanggalMulai.trim();
    }
    if (tanggalSelesai != null && tanggalSelesai.trim().isNotEmpty) {
      query['tanggal_selesai'] = tanggalSelesai.trim();
    }

    // Fallback ke konversi bulan/tahun bila rentang tanggal eksplisit tidak diisi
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

    if (statusKehadiran != null &&
        statusKehadiran.trim().isNotEmpty &&
        statusKehadiran.trim().toLowerCase() != 'semua') {
      query['status_kehadiran'] = statusKehadiran.trim();
    }

    if (idDepartment != null && idDepartment > 0) {
      query['id_department'] = idDepartment.toString();
    }

    if (idEmployee != null && idEmployee > 0) {
      query['id_employee'] = idEmployee.toString();
    }

    final res = await _apiClient.get(
      ApiConfig.attendancesUrl,
      queryParameters: query,
    );

    if (!res.isSuccess) {
      return AttendanceHistoryResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    final items = res
        .extractList()
        .whereType<Map<String, dynamic>>()
        .map(AttendanceModel.fromJson)
        .toList();

    return AttendanceHistoryResult.success(
      items: items,
      meta: res.extractPaginationMeta(),
      message: res.message,
    );
  }

  /// Mengambil detail 1 presensi harian (`GET /api/attendances/{id}`).
  Future<AttendanceFetchResult<AttendanceModel>> fetchAttendanceDetail(
    int idAttendance,
  ) async {
    final res = await _apiClient.get(
      ApiConfig.attendanceDetailUrl(idAttendance),
    );
    if (!res.isSuccess) {
      return AttendanceFetchResult.failure(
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
      return AttendanceFetchResult.failure(
        'Detail presensi tidak ditemukan pada respons server.',
        statusCode: res.statusCode,
        errorType: ApiErrorType.parseError,
      );
    }

    return AttendanceFetchResult.success(
      AttendanceModel.fromJson(data),
      message: res.message,
    );
  }
}
