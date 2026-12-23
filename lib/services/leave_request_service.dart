import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../core/utils/formatters.dart';
import '../models/leave_request_model.dart';
import 'token_storage_service.dart';

/// Callback penyimpan file lampiran izin/sakit yang diunduh secara terautentikasi.
/// Dapat diinjeksi pada pengujian otomatis tanpa menyentuh platform channel.
typedef LeaveAttachmentSaver = Future<String?> Function(
  LeaveAttachmentFile file,
);

/// Hasil pengambilan file lampiran (`GET /api/leave-requests/{id}/attachment`).
class LeaveAttachmentResult {
  final bool isSuccess;
  final LeaveAttachmentFile? file;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const LeaveAttachmentResult._({
    required this.isSuccess,
    this.file,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory LeaveAttachmentResult.success(
    LeaveAttachmentFile file, {
    String message = 'Lampiran berhasil dimuat.',
    int statusCode = 200,
  }) {
    return LeaveAttachmentResult._(
      isSuccess: true,
      file: file,
      message: message,
      statusCode: statusCode,
      errorType: ApiErrorType.none,
    );
  }

  factory LeaveAttachmentResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return LeaveAttachmentResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }

  bool get isUnauthorized =>
      statusCode == 401 || errorType == ApiErrorType.unauthorized;
  bool get isForbidden =>
      statusCode == 403 || errorType == ApiErrorType.forbidden;
  bool get isNotFound =>
      statusCode == 404 || errorType == ApiErrorType.notFound;
  bool get isUnsupportedMediaType =>
      statusCode == 415 || errorType == ApiErrorType.unsupportedMediaType;
}

/// Hasil daftar pengajuan izin/sakit (`GET /api/leave-requests`) beserta metadata pagination.
class LeaveRequestListResult {
  final bool isSuccess;
  final List<LeaveRequestModel> items;
  final PaginatedMeta? meta;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;

  const LeaveRequestListResult._({
    required this.isSuccess,
    this.items = const [],
    this.meta,
    required this.message,
    this.statusCode,
    required this.errorType,
  });

  factory LeaveRequestListResult.success({
    required List<LeaveRequestModel> items,
    PaginatedMeta? meta,
    String message = 'Daftar pengajuan izin dan sakit berhasil diambil.',
  }) {
    return LeaveRequestListResult._(
      isSuccess: true,
      items: items,
      meta: meta,
      message: message,
      statusCode: 200,
      errorType: ApiErrorType.none,
    );
  }

  factory LeaveRequestListResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return LeaveRequestListResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }
}

/// Hasil operasi satu pengajuan (`GET/POST /api/leave-requests`, `approve`, atau `reject`).
class LeaveRequestDetailResult {
  final bool isSuccess;
  final LeaveRequestModel? item;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;
  final Map<String, List<String>> fieldErrors;
  final List<String> syncedAttendanceDates;

  const LeaveRequestDetailResult._({
    required this.isSuccess,
    this.item,
    required this.message,
    this.statusCode,
    required this.errorType,
    this.fieldErrors = const {},
    this.syncedAttendanceDates = const [],
  });

  factory LeaveRequestDetailResult.success(
    LeaveRequestModel item, {
    required String message,
    int statusCode = 200,
    List<String> syncedAttendanceDates = const [],
  }) {
    return LeaveRequestDetailResult._(
      isSuccess: true,
      item: item,
      message: message,
      statusCode: statusCode,
      errorType: ApiErrorType.none,
      syncedAttendanceDates: syncedAttendanceDates,
    );
  }

  factory LeaveRequestDetailResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
    Map<String, List<String>> fieldErrors = const {},
  }) {
    return LeaveRequestDetailResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
      fieldErrors: fieldErrors,
    );
  }
}

/// Service pengajuan & verifikasi izin/sakit menggunakan `ApiClient` terpusat.
///
/// Endpoint terverifikasi:
/// - `GET /api/leave-requests` (Karyawan: data pribadi; HR/Admin: seluruh karyawan)
/// - `GET /api/leave-requests/{id}` (detail 1 pengajuan)
/// - `GET /api/leave-requests/{id}/attachment` (preview/unduh lampiran terautentikasi)
/// - `POST /api/leave-requests` (khusus `role:karyawan`, multipart upload `lampiran`)
/// - `POST /api/leave-requests/{id}/approve` (khusus `role:hr`, body `catatan_hr` opsional)
/// - `POST /api/leave-requests/{id}/reject` (khusus `role:hr`, body `catatan_hr` opsional)
class LeaveRequestService {
  final ApiClient _apiClient;

  static const Set<String> _supportedAttachmentMimes = {
    'image/jpeg',
    'image/jpg',
    'image/png',
    'application/pdf',
  };

  LeaveRequestService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Penyimpan file bawaan menggunakan `FilePicker.saveFile` (Android SAF / pilihan pengguna),
  /// sehingga dokumen sensitif tidak disimpan bebas ke folder publik tanpa izin pengguna.
  static Future<String?> saveAttachmentFile(LeaveAttachmentFile file) async {
    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'Simpan ${file.filename}',
      fileName: file.filename,
      bytes: file.bytes,
    );
    return savedUri?.toString();
  }

  /// Mengambil daftar pengajuan izin dan sakit (`GET /api/leave-requests`).
  Future<LeaveRequestListResult> fetchLeaveRequests({
    String? jenisPengajuan,
    String? statusPengajuan,
    String? tanggalMulai,
    String? tanggalSelesai,
    int? idEmployee,
    int? bulan,
    int? tahun,
    int page = 1,
    int perPage = 15,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'per_page': perPage.clamp(1, 100).toString(),
    };

    if (idEmployee != null && idEmployee > 0) {
      query['id_employee'] = idEmployee.toString();
    }

    if (jenisPengajuan != null &&
        jenisPengajuan.trim().isNotEmpty &&
        jenisPengajuan.trim().toLowerCase() != 'semua') {
      query['jenis_pengajuan'] = jenisPengajuan.trim();
    }

    if (statusPengajuan != null &&
        statusPengajuan.trim().isNotEmpty &&
        statusPengajuan.trim().toLowerCase() != 'semua') {
      query['status_pengajuan'] = statusPengajuan.trim();
    }

    if (tanggalMulai != null && tanggalMulai.trim().isNotEmpty) {
      query['tanggal_mulai'] = tanggalMulai.trim();
    }
    if (tanggalSelesai != null && tanggalSelesai.trim().isNotEmpty) {
      query['tanggal_selesai'] = tanggalSelesai.trim();
    }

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

    final res = await _apiClient.get(
      ApiConfig.leaveRequestsUrl,
      queryParameters: query,
    );

    if (!res.isSuccess) {
      return LeaveRequestListResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    final items = res
        .extractList()
        .whereType<Map<String, dynamic>>()
        .map(LeaveRequestModel.fromJson)
        .toList();

    return LeaveRequestListResult.success(
      items: items,
      meta: res.extractPaginationMeta(),
      message: res.message,
    );
  }

  /// Mengambil detail 1 pengajuan (`GET /api/leave-requests/{id}`).
  Future<LeaveRequestDetailResult> fetchLeaveRequestDetail(
    int idLeaveRequest,
  ) async {
    final res = await _apiClient.get(
      ApiConfig.leaveRequestDetailUrl(idLeaveRequest),
    );
    if (!res.isSuccess) {
      return LeaveRequestDetailResult.failure(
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
      return LeaveRequestDetailResult.failure(
        'Detail pengajuan tidak ditemukan pada respons server.',
        statusCode: res.statusCode,
        errorType: ApiErrorType.parseError,
      );
    }

    return LeaveRequestDetailResult.success(
      LeaveRequestModel.fromJson(data),
      message: res.message,
      statusCode: res.statusCode ?? 200,
    );
  }

  /// Mengirim pengajuan izin/sakit baru (`POST /api/leave-requests`) menggunakan multipart/form-data.
  ///
  /// Nama field multipart mengikuti kontrak backend persis:
  /// - `jenis_pengajuan` (`Izin` | `Sakit`)
  /// - `tanggal_mulai` (`YYYY-MM-DD`)
  /// - `tanggal_selesai` (`YYYY-MM-DD`)
  /// - `alasan` (string max 1000)
  /// - `lampiran` (opsional, file `pdf/jpg/jpeg/png` max 2MB)
  Future<LeaveRequestDetailResult> submitLeaveRequest({
    required String jenisPengajuan,
    required DateTime tanggalMulai,
    required DateTime tanggalSelesai,
    required String alasan,
    PickedAttachment? attachment,
  }) async {
    final typeError = LeaveRequestValidator.validateType(jenisPengajuan);
    if (typeError != null) {
      return LeaveRequestDetailResult.failure(
        typeError,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final dateError = LeaveRequestValidator.validateDateRange(
      tanggalMulai,
      tanggalSelesai,
    );
    if (dateError != null) {
      return LeaveRequestDetailResult.failure(
        dateError,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final reasonError = LeaveRequestValidator.validateReason(alasan);
    if (reasonError != null) {
      return LeaveRequestDetailResult.failure(
        reasonError,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final fileError = LeaveRequestValidator.validateAttachment(attachment);
    if (fileError != null) {
      return LeaveRequestDetailResult.failure(
        fileError,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final fields = <String, String>{
      'jenis_pengajuan': jenisPengajuan.trim(),
      'tanggal_mulai': AppFormatters.toIsoDate(tanggalMulai),
      'tanggal_selesai': AppFormatters.toIsoDate(tanggalSelesai),
      'alasan': alasan.trim(),
    };

    final files = <http.MultipartFile>[];
    if (attachment != null) {
      files.add(
        http.MultipartFile.fromBytes(
          'lampiran',
          attachment.bytes,
          filename: attachment.fileName,
        ),
      );
    }

    final res = await _apiClient.postMultipart(
      ApiConfig.leaveRequestsUrl,
      fields: fields,
      files: files,
      timeout: const Duration(seconds: 25),
    );

    if (!res.isSuccess) {
      return LeaveRequestDetailResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
        fieldErrors: res.fieldErrors,
      );
    }

    final map = res.jsonMap;
    final data = map?['data'] is Map<String, dynamic>
        ? map!['data'] as Map<String, dynamic>
        : null;

    final created = data != null
        ? LeaveRequestModel.fromJson(data)
        : LeaveRequestModel(
            idLeaveRequest: 0,
            idEmployee: 0,
            jenisPengajuan: fields['jenis_pengajuan']!,
            tanggalMulai: fields['tanggal_mulai']!,
            tanggalSelesai: fields['tanggal_selesai']!,
            alasan: fields['alasan']!,
            lampiranPath: attachment?.fileName,
            statusPengajuan: 'Menunggu',
          );

    return LeaveRequestDetailResult.success(
      created,
      message: res.message,
      statusCode: res.statusCode ?? 201,
    );
  }

  /// Menyetujui pengajuan izin/sakit (`POST /api/leave-requests/{id}/approve` — KHUSUS ROLE HR).
  ///
  /// Kontrak backend Laravel (`LeaveRequestController@approve`):
  /// - Request body: `{ "catatan_hr": string? }` (nullable, max 1000)
  /// - Response 200: `{ "message": "...", "synced_attendance_dates": [...], "data": { ... } }`
  Future<LeaveRequestDetailResult> approveLeaveRequest(
    int idLeaveRequest, {
    String? catatanHr,
  }) async {
    final trimmedNote = catatanHr?.trim();
    if (trimmedNote != null && trimmedNote.length > 1000) {
      return LeaveRequestDetailResult.failure(
        'Catatan HR tidak boleh melebihi 1000 karakter.',
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final body = <String, dynamic>{
      if (trimmedNote != null && trimmedNote.isNotEmpty)
        'catatan_hr': trimmedNote,
    };

    final res = await _apiClient.post(
      ApiConfig.leaveRequestApproveUrl(idLeaveRequest),
      body: body,
    );

    if (!res.isSuccess) {
      return LeaveRequestDetailResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
        fieldErrors: res.fieldErrors,
      );
    }

    final map = res.jsonMap;
    final data = map?['data'] is Map<String, dynamic>
        ? map!['data'] as Map<String, dynamic>
        : null;
    final rawDates = map?['synced_attendance_dates'];
    final syncedDates = rawDates is List
        ? rawDates.map((e) => e.toString()).toList()
        : const <String>[];

    final updated = data != null
        ? LeaveRequestModel.fromJson(data)
        : LeaveRequestModel(
            idLeaveRequest: idLeaveRequest,
            idEmployee: 0,
            jenisPengajuan: 'Izin',
            tanggalMulai: '',
            tanggalSelesai: '',
            alasan: '',
            statusPengajuan: 'Disetujui',
            catatanHr: trimmedNote,
          );

    return LeaveRequestDetailResult.success(
      updated,
      message: res.message,
      statusCode: res.statusCode ?? 200,
      syncedAttendanceDates: syncedDates,
    );
  }

  /// Menolak pengajuan izin/sakit (`POST /api/leave-requests/{id}/reject` — KHUSUS ROLE HR).
  ///
  /// Kontrak backend Laravel (`LeaveRequestController@reject`):
  /// - Request body: `{ "catatan_hr": string? }` (nullable, max 1000)
  /// - Response 200: `{ "message": "...", "data": { ... } }`
  Future<LeaveRequestDetailResult> rejectLeaveRequest(
    int idLeaveRequest, {
    String? catatanHr,
  }) async {
    final trimmedNote = catatanHr?.trim();
    if (trimmedNote != null && trimmedNote.length > 1000) {
      return LeaveRequestDetailResult.failure(
        'Catatan HR tidak boleh melebihi 1000 karakter.',
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final body = <String, dynamic>{
      if (trimmedNote != null && trimmedNote.isNotEmpty)
        'catatan_hr': trimmedNote,
    };

    final res = await _apiClient.post(
      ApiConfig.leaveRequestRejectUrl(idLeaveRequest),
      body: body,
    );

    if (!res.isSuccess) {
      return LeaveRequestDetailResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
        fieldErrors: res.fieldErrors,
      );
    }

    final map = res.jsonMap;
    final data = map?['data'] is Map<String, dynamic>
        ? map!['data'] as Map<String, dynamic>
        : null;

    final updated = data != null
        ? LeaveRequestModel.fromJson(data)
        : LeaveRequestModel(
            idLeaveRequest: idLeaveRequest,
            idEmployee: 0,
            jenisPengajuan: 'Izin',
            tanggalMulai: '',
            tanggalSelesai: '',
            alasan: '',
            statusPengajuan: 'Ditolak',
            catatanHr: trimmedNote,
          );

    return LeaveRequestDetailResult.success(
      updated,
      message: res.message,
      statusCode: res.statusCode ?? 200,
    );
  }

  /// Mengambil bytes lampiran pengajuan secara terautentikasi melalui
  /// `GET /api/leave-requests/{id}/attachment` (mode preview) atau
  /// `GET /api/leave-requests/{id}/attachment?download=1` (mode download).
  ///
  /// - Selalu mengirim Bearer Token Sanctum melalui `ApiClient.downloadBytes`.
  /// - Menggunakan ID pengajuan, BUKAN path internal server atau URL `/storage/...`.
  Future<LeaveAttachmentResult> fetchAttachment(
    int idLeaveRequest, {
    bool download = false,
    String? fallbackFileName,
  }) async {
    if (idLeaveRequest <= 0) {
      return LeaveAttachmentResult.failure(
        'ID pengajuan tidak valid untuk mengakses lampiran.',
        statusCode: 404,
        errorType: ApiErrorType.notFound,
      );
    }

    final res = await _apiClient.downloadBytes(
      ApiConfig.leaveRequestAttachmentUrl(idLeaveRequest),
      queryParameters: download ? const {'download': '1'} : null,
      timeout: const Duration(seconds: 30),
    );

    if (!res.isSuccess) {
      return LeaveAttachmentResult.failure(
        res.message,
        statusCode: res.statusCode,
        errorType: res.errorType,
      );
    }

    final bytes = res.bytes;
    if (bytes == null || bytes.isEmpty) {
      return LeaveAttachmentResult.failure(
        'File lampiran kosong atau tidak dapat dibaca.',
        statusCode: res.statusCode,
        errorType: ApiErrorType.parseError,
      );
    }

    final rawContentType =
        _readHeader(res.responseHeaders, 'content-type') ?? '';
    final normalizedMime = rawContentType.split(';').first.trim().toLowerCase();
    if (!_supportedAttachmentMimes.contains(normalizedMime)) {
      return LeaveAttachmentResult.failure(
        'Format file lampiran tidak didukung ($normalizedMime).',
        statusCode: 415,
        errorType: ApiErrorType.unsupportedMediaType,
      );
    }

    final contentDisposition = _readHeader(
      res.responseHeaders,
      'content-disposition',
    );
    final defaultExt = _extensionFromMime(normalizedMime);
    final sanitizedFallback = _sanitizeFilename(fallbackFileName);
    final defaultName =
        sanitizedFallback ?? 'lampiran_pengajuan_$idLeaveRequest.$defaultExt';
    final filename = _extractFilename(contentDisposition, defaultName);

    return LeaveAttachmentResult.success(
      LeaveAttachmentFile(
        filename: filename,
        contentType: normalizedMime,
        bytes: bytes,
      ),
      message: download
          ? 'Lampiran berhasil diunduh dan siap disimpan.'
          : 'Lampiran berhasil dimuat.',
      statusCode: res.statusCode ?? 200,
    );
  }

  String? _readHeader(Map<String, String> headers, String key) {
    final target = key.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target) {
        return entry.value;
      }
    }
    return null;
  }

  String _extensionFromMime(String mime) {
    switch (mime) {
      case 'application/pdf':
        return 'pdf';
      case 'image/png':
        return 'png';
      case 'image/jpeg':
      case 'image/jpg':
      default:
        return 'jpg';
    }
  }

  String? _sanitizeFilename(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '-') return null;
    final segments = trimmed.split(RegExp(r'[/\\]'));
    final base = segments.isNotEmpty ? segments.last.trim() : trimmed;
    if (base.isEmpty || base == '.' || base == '..') return null;
    return base;
  }

  String _extractFilename(String? contentDisposition, String fallback) {
    if (contentDisposition == null || contentDisposition.trim().isEmpty) {
      return fallback;
    }

    // Prioritaskan RFC 5987 filename*=UTF-8''...
    final utf8Match = RegExp(
      r'''filename\*\s*=\s*(?:UTF-8'')?["']?([^;"']+)["']?''',
      caseSensitive: false,
    ).firstMatch(contentDisposition);
    if (utf8Match != null) {
      final raw = utf8Match.group(1)?.trim();
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = Uri.decodeFull(raw);
          final safe = _sanitizeFilename(decoded);
          if (safe != null) return safe;
        } catch (_) {
          final safe = _sanitizeFilename(raw);
          if (safe != null) return safe;
        }
      }
    }

    final match = RegExp(
      r'''filename\s*=\s*"?([^";]+)"?''',
      caseSensitive: false,
    ).firstMatch(contentDisposition);
    final extracted = _sanitizeFilename(match?.group(1));
    return extracted ?? fallback;
  }
}
