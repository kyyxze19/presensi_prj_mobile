import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../models/holiday_model.dart';
import '../models/work_schedule_model.dart';
import 'token_storage_service.dart';

/// Hasil pengambilan jadwal kerja pribadi (`GET /api/my-schedule`).
class MyScheduleResult {
  final bool isSuccess;
  final MyScheduleModel? data;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const MyScheduleResult._({
    required this.isSuccess,
    this.data,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory MyScheduleResult.success(
    MyScheduleModel? data, {
    String message = 'Jadwal kerja berhasil dimuat.',
  }) {
    return MyScheduleResult._(
      isSuccess: true,
      data: data,
      message: message,
      statusCode: 200,
      errorType: ApiErrorType.none,
    );
  }

  factory MyScheduleResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return MyScheduleResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }
}

/// Hasil pengambilan daftar hari libur (`GET /api/holidays`).
class HolidayListResult {
  final bool isSuccess;
  final List<HolidayModel> items;
  final PaginatedMeta? meta;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const HolidayListResult._({
    required this.isSuccess,
    this.items = const [],
    this.meta,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory HolidayListResult.success({
    required List<HolidayModel> items,
    PaginatedMeta? meta,
    String message = 'Daftar hari libur berhasil dimuat.',
  }) {
    return HolidayListResult._(
      isSuccess: true,
      items: items,
      meta: meta,
      message: message,
      statusCode: 200,
      errorType: ApiErrorType.none,
    );
  }

  factory HolidayListResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return HolidayListResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }
}

/// Service terpusat (via `ApiClient`) untuk jadwal kerja pribadi & kalender hari libur.
class ScheduleHolidayService {
  final ApiClient _apiClient;

  ScheduleHolidayService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Mengambil jadwal kerja aktif & evaluasi hari ini karyawan login (`GET /api/my-schedule`).
  Future<MyScheduleResult> fetchMySchedule() async {
    final res = await _apiClient.get(ApiConfig.myScheduleUrl);
    if (!res.isSuccess) {
      return MyScheduleResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    if (res.jsonMap == null) {
      return MyScheduleResult.success(null, message: res.message);
    }

    final parsed = MyScheduleModel.fromJson(res.jsonMap!);
    return MyScheduleResult.success(parsed, message: res.message);
  }

  /// Mengambil daftar hari libur dari backend (`GET /api/holidays`).
  /// Tidak ada daftar hari libur statis/hardcoded — seluruh data berasal dari server.
  Future<HolidayListResult> fetchHolidays({
    int? bulan,
    int? tahun,
    int page = 1,
    int perPage = 31,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.clamp(1, 100).toString(),
    };
    if (tahun != null) query['tahun'] = tahun.toString();
    if (bulan != null) query['bulan'] = bulan.toString();

    final res = await _apiClient.get(
      ApiConfig.holidaysUrl,
      queryParameters: query,
    );

    if (!res.isSuccess) {
      return HolidayListResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    final items =
        res
            .extractList()
            .whereType<Map<String, dynamic>>()
            .map(HolidayModel.fromJson)
            .toList()
          ..sort((a, b) => a.tanggal.compareTo(b.tanggal));

    return HolidayListResult.success(
      items: items,
      meta: res.extractPaginationMeta(),
      message: res.message,
    );
  }
}
