import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../services/token_storage_service.dart';
import '../config/api_config.dart';

/// Klasifikasi tipe error API terstandar untuk membedakan error sesi vs jaringan/offline.
enum ApiErrorType {
  none,
  unauthorized, // HTTP 401 (token tidak valid / kadaluarsa)
  forbidden, // HTTP 403 (tidak memiliki hak akses role / akun nonaktif)
  notFound, // HTTP 404
  unsupportedMediaType, // HTTP 415 (format file tidak didukung)
  validation, // HTTP 422 (validasi Laravel / missing_features / rejected)
  rateLimited, // HTTP 429 (throttle)
  serverError, // HTTP 500+
  networkOffline, // SocketException / ClientException (server tidak terjangkau)
  timeout, // TimeoutException
  parseError, // Format JSON tidak valid
  unknown,
}

/// Struktur pagination standar Laravel (`paginate()`)
class PaginatedMeta {
  final int currentPage;
  final int lastPage;
  final int perPage;
  final int total;

  const PaginatedMeta({
    required this.currentPage,
    required this.lastPage,
    required this.perPage,
    required this.total,
  });

  bool get hasNextPage => currentPage < lastPage;
  bool get hasPreviousPage => currentPage > 1;

  factory PaginatedMeta.fromMap(Map<String, dynamic> map) {
    int parseInt(dynamic v, int fallback) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '') ?? fallback;
    }

    return PaginatedMeta(
      currentPage: parseInt(map['current_page'], 1),
      lastPage: parseInt(map['last_page'], 1),
      perPage: parseInt(map['per_page'], 15),
      total: parseInt(map['total'], 0),
    );
  }
}

/// Wrapper respons terstandar dari `ApiClient`.
class ApiResponse {
  final bool isSuccess;
  final int? statusCode;
  final ApiErrorType errorType;
  final String message;
  final dynamic rawBody;
  final Map<String, dynamic>? jsonMap;
  final Uint8List? bytes;
  final Map<String, String> responseHeaders;
  final Map<String, List<String>> fieldErrors;
  final List<String> missingFeatures;
  final List<Map<String, dynamic>> rejectedItems;

  const ApiResponse({
    required this.isSuccess,
    this.statusCode,
    required this.errorType,
    required this.message,
    this.rawBody,
    this.jsonMap,
    this.bytes,
    this.responseHeaders = const {},
    this.fieldErrors = const {},
    this.missingFeatures = const [],
    this.rejectedItems = const [],
  });

  bool get isUnauthorized => errorType == ApiErrorType.unauthorized;
  bool get isForbidden => errorType == ApiErrorType.forbidden;
  bool get isValidationError => errorType == ApiErrorType.validation;
  bool get isRateLimited => errorType == ApiErrorType.rateLimited;
  bool get isNotFound => errorType == ApiErrorType.notFound;
  bool get isOfflineOrTimeout =>
      errorType == ApiErrorType.networkOffline ||
      errorType == ApiErrorType.timeout;

  /// Ekstrak list item dari respons Laravel (mendukung `[...]`, `{data: [...]}`, dan paginator `{data: {data: [...]}}`).
  List<dynamic> extractList() {
    final body = rawBody;
    if (body is List) return body;
    if (body is Map<String, dynamic>) {
      final data = body['data'];
      if (data is List) return data;
      if (data is Map<String, dynamic>) {
        if (data['data'] is List) return data['data'] as List;
        return [data];
      }
    }
    return const [];
  }

  /// Ekstrak metadata pagination Laravel bila tersedia (`data`, `meta`, atau root).
  PaginatedMeta? extractPaginationMeta() {
    if (jsonMap == null) return null;
    final meta = jsonMap!['meta'];
    if (meta is Map<String, dynamic> && meta.containsKey('current_page')) {
      return PaginatedMeta.fromMap(meta);
    }
    final data = jsonMap!['data'];
    if (data is Map<String, dynamic> && data.containsKey('current_page')) {
      return PaginatedMeta.fromMap(data);
    }
    if (jsonMap!.containsKey('current_page')) {
      return PaginatedMeta.fromMap(jsonMap!);
    }
    return null;
  }
}

/// Callback global ketika server mengembalikan HTTP 401 (token tidak valid / sesi berakhir)
/// atau HTTP 403 karena akun dinonaktifkan oleh middleware `active.user`.
typedef UnauthorizedHandler = FutureOr<void> Function(String reason);

/// HTTP Client terpusat aplikasi Flutter untuk komunikasi REST API dengan backend Laravel Sanctum.
///
/// Menangani:
/// - Injeksi Bearer token otomatis dari `TokenStorageService`
/// - Base URL dinamis dari `ApiConfig.baseUrl`
/// - Method GET, POST, PUT, PATCH, DELETE, Multipart upload, & Download bytes (CSV/PDF)
/// - Penanganan HTTP 401, 403, 422, 429, 500+, Timeout, dan Koneksi Offline
/// - Keamanan: TIDAK PERNAH mencetak token, password, atau payload sensitif ke log.
class ApiClient {
  final TokenStorageService _tokenStorage;
  final http.Client _httpClient;
  UnauthorizedHandler? onUnauthorized;

  ApiClient({
    TokenStorageService? tokenStorage,
    http.Client? httpClient,
    this.onUnauthorized,
  }) : _tokenStorage = tokenStorage ?? TokenStorageService(),
       _httpClient = httpClient ?? http.Client();

  Uri _buildUri(String urlOrPath, {Map<String, String>? queryParameters}) {
    final fullUrl =
        urlOrPath.startsWith('http://') || urlOrPath.startsWith('https://')
        ? urlOrPath
        : '${ApiConfig.normalizeBaseUrl(ApiConfig.baseUrl)}/${urlOrPath.replaceFirst(RegExp(r'^/'), '')}';

    final baseUri = Uri.parse(fullUrl);
    if (queryParameters == null || queryParameters.isEmpty) {
      return baseUri;
    }

    final merged = <String, String>{
      ...baseUri.queryParameters,
      ...queryParameters,
    };
    return baseUri.replace(queryParameters: merged);
  }

  Future<Map<String, String>?> _buildHeaders({
    required bool requiresAuth,
    bool isJsonBody = false,
    String accept = 'application/json',
    Map<String, String>? extraHeaders,
  }) async {
    final headers = <String, String>{
      'Accept': accept,
      if (isJsonBody) 'Content-Type': 'application/json',
      ...?extraHeaders,
    };

    if (requiresAuth) {
      final token = await _tokenStorage.getToken();
      if (token == null || token.isEmpty) {
        return null;
      }
      headers['Authorization'] = 'Bearer $token';
    }

    return headers;
  }

  Future<ApiResponse> get(
    String urlOrPath, {
    Map<String, String>? queryParameters,
    bool requiresAuth = true,
    bool triggerUnauthorizedCallback = true,
    Duration? timeout,
  }) {
    return _executeJsonRequest(
      method: 'GET',
      urlOrPath: urlOrPath,
      queryParameters: queryParameters,
      requiresAuth: requiresAuth,
      triggerUnauthorizedCallback: triggerUnauthorizedCallback,
      timeout: timeout,
    );
  }

  Future<ApiResponse> post(
    String urlOrPath, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
    bool requiresAuth = true,
    bool triggerUnauthorizedCallback = true,
    Duration? timeout,
  }) {
    return _executeJsonRequest(
      method: 'POST',
      urlOrPath: urlOrPath,
      body: body,
      queryParameters: queryParameters,
      requiresAuth: requiresAuth,
      triggerUnauthorizedCallback: triggerUnauthorizedCallback,
      timeout: timeout,
    );
  }

  Future<ApiResponse> put(
    String urlOrPath, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
    bool requiresAuth = true,
    bool triggerUnauthorizedCallback = true,
    Duration? timeout,
  }) {
    return _executeJsonRequest(
      method: 'PUT',
      urlOrPath: urlOrPath,
      body: body,
      queryParameters: queryParameters,
      requiresAuth: requiresAuth,
      triggerUnauthorizedCallback: triggerUnauthorizedCallback,
      timeout: timeout,
    );
  }

  Future<ApiResponse> patch(
    String urlOrPath, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
    bool requiresAuth = true,
    bool triggerUnauthorizedCallback = true,
    Duration? timeout,
  }) {
    return _executeJsonRequest(
      method: 'PATCH',
      urlOrPath: urlOrPath,
      body: body,
      queryParameters: queryParameters,
      requiresAuth: requiresAuth,
      triggerUnauthorizedCallback: triggerUnauthorizedCallback,
      timeout: timeout,
    );
  }

  Future<ApiResponse> delete(
    String urlOrPath, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
    bool requiresAuth = true,
    bool triggerUnauthorizedCallback = true,
    Duration? timeout,
  }) {
    return _executeJsonRequest(
      method: 'DELETE',
      urlOrPath: urlOrPath,
      body: body,
      queryParameters: queryParameters,
      requiresAuth: requiresAuth,
      triggerUnauthorizedCallback: triggerUnauthorizedCallback,
      timeout: timeout,
    );
  }

  /// Mengirim multipart/form-data (misalnya lampiran bukti izin/sakit PDF/JPG/PNG).
  Future<ApiResponse> postMultipart(
    String urlOrPath, {
    Map<String, String> fields = const {},
    List<http.MultipartFile> files = const [],
    bool requiresAuth = true,
    bool triggerUnauthorizedCallback = true,
    Duration? timeout,
  }) async {
    final headers = await _buildHeaders(requiresAuth: requiresAuth);
    if (headers == null) {
      return const ApiResponse(
        isSuccess: false,
        statusCode: 401,
        errorType: ApiErrorType.unauthorized,
        message: 'Sesi token login tidak ditemukan. Silakan login kembali.',
      );
    }

    final uri = _buildUri(urlOrPath);
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(headers)
      ..fields.addAll(fields)
      ..files.addAll(files);

    try {
      final streamed = await _httpClient
          .send(request)
          .timeout(timeout ?? ApiConfig.requestTimeout);
      final response = await http.Response.fromStream(streamed);
      return await _processJsonResponse(
        response,
        triggerUnauthorizedCallback: triggerUnauthorizedCallback,
      );
    } catch (e) {
      return _handleException(e);
    }
  }

  /// Mengunduh file biner (misalnya ekspor laporan CSV atau PDF dari backend Laravel).
  Future<ApiResponse> downloadBytes(
    String urlOrPath, {
    Map<String, String>? queryParameters,
    bool requiresAuth = true,
    bool triggerUnauthorizedCallback = true,
    Duration? timeout,
  }) async {
    final headers = await _buildHeaders(
      requiresAuth: requiresAuth,
      accept: '*/*',
    );
    if (headers == null) {
      return const ApiResponse(
        isSuccess: false,
        statusCode: 401,
        errorType: ApiErrorType.unauthorized,
        message: 'Sesi token login tidak ditemukan. Silakan login kembali.',
      );
    }

    final uri = _buildUri(urlOrPath, queryParameters: queryParameters);

    try {
      final response = await _httpClient
          .get(uri, headers: headers)
          .timeout(timeout ?? const Duration(seconds: 30));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(
          isSuccess: true,
          statusCode: response.statusCode,
          errorType: ApiErrorType.none,
          message: 'File berhasil diunduh.',
          bytes: response.bodyBytes,
          responseHeaders: response.headers,
        );
      }

      return await _processJsonResponse(
        response,
        triggerUnauthorizedCallback: triggerUnauthorizedCallback,
      );
    } catch (e) {
      return _handleException(e);
    }
  }

  Future<ApiResponse> _executeJsonRequest({
    required String method,
    required String urlOrPath,
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
    required bool requiresAuth,
    required bool triggerUnauthorizedCallback,
    Duration? timeout,
  }) async {
    final hasBody = body != null;
    final headers = await _buildHeaders(
      requiresAuth: requiresAuth,
      isJsonBody: hasBody,
    );

    if (headers == null) {
      return const ApiResponse(
        isSuccess: false,
        statusCode: 401,
        errorType: ApiErrorType.unauthorized,
        message: 'Sesi token login tidak ditemukan. Silakan login kembali.',
      );
    }

    final uri = _buildUri(urlOrPath, queryParameters: queryParameters);
    final effectiveTimeout = timeout ?? ApiConfig.requestTimeout;
    final encodedBody = hasBody ? jsonEncode(body) : null;

    try {
      late final http.Response response;
      switch (method) {
        case 'GET':
          response = await _httpClient
              .get(uri, headers: headers)
              .timeout(effectiveTimeout);
          break;
        case 'POST':
          response = await _httpClient
              .post(uri, headers: headers, body: encodedBody)
              .timeout(effectiveTimeout);
          break;
        case 'PUT':
          response = await _httpClient
              .put(uri, headers: headers, body: encodedBody)
              .timeout(effectiveTimeout);
          break;
        case 'PATCH':
          response = await _httpClient
              .patch(uri, headers: headers, body: encodedBody)
              .timeout(effectiveTimeout);
          break;
        case 'DELETE':
          response = await _httpClient
              .delete(uri, headers: headers, body: encodedBody)
              .timeout(effectiveTimeout);
          break;
        default:
          throw UnsupportedError('HTTP method tidak didukung: $method');
      }

      return await _processJsonResponse(
        response,
        triggerUnauthorizedCallback: triggerUnauthorizedCallback,
      );
    } catch (e) {
      return _handleException(e);
    }
  }

  Future<ApiResponse> _processJsonResponse(
    http.Response response, {
    required bool triggerUnauthorizedCallback,
  }) async {
    final statusCode = response.statusCode;
    dynamic decoded;
    Map<String, dynamic>? jsonMap;

    if (response.body.isNotEmpty) {
      try {
        decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          jsonMap = decoded;
        }
      } catch (_) {
        if (statusCode >= 200 && statusCode < 300) {
          return ApiResponse(
            isSuccess: false,
            statusCode: statusCode,
            errorType: ApiErrorType.parseError,
            message:
                'Respons server tidak sesuai format JSON yang diharapkan (Kode: $statusCode).',
            responseHeaders: response.headers,
          );
        }
      }
    }

    if (statusCode >= 200 && statusCode < 300) {
      final msg =
          jsonMap?['message']?.toString() ?? 'Permintaan berhasil diproses.';
      return ApiResponse(
        isSuccess: true,
        statusCode: statusCode,
        errorType: ApiErrorType.none,
        message: msg,
        rawBody: decoded,
        jsonMap: jsonMap,
        responseHeaders: response.headers,
      );
    }

    final fieldErrors = _parseFieldErrors(jsonMap);
    final missingFeatures = _parseMissingFeatures(jsonMap);
    final rejectedItems = _parseRejectedItems(jsonMap);

    final extractedMsg = _extractErrorMessage(
      jsonMap: jsonMap,
      fieldErrors: fieldErrors,
      statusCode: statusCode,
      headers: response.headers,
    );

    final errorType = _mapStatusToErrorType(statusCode);

    // Paksa logout otomatis ketika server menyatakan sesi tidak valid (401)
    // atau akun dinonaktifkan di tengah sesi oleh middleware active.user.
    if (triggerUnauthorizedCallback && onUnauthorized != null) {
      final lowerMsg = extractedMsg.toLowerCase();
      final isInactiveAccount =
          statusCode == 403 &&
          (lowerMsg.contains('tidak aktif') || lowerMsg.contains('nonaktif'));
      if (statusCode == 401 || isInactiveAccount) {
        await onUnauthorized!(extractedMsg);
      }
    }

    return ApiResponse(
      isSuccess: false,
      statusCode: statusCode,
      errorType: errorType,
      message: extractedMsg,
      rawBody: decoded,
      jsonMap: jsonMap,
      responseHeaders: response.headers,
      fieldErrors: fieldErrors,
      missingFeatures: missingFeatures,
      rejectedItems: rejectedItems,
    );
  }

  ApiResponse _handleException(Object e) {
    if (e is SocketException) {
      return ApiResponse(
        isSuccess: false,
        errorType: ApiErrorType.networkOffline,
        message:
            'Tidak dapat terhubung ke server backend (${ApiConfig.baseUrl}). '
            'Periksa koneksi Wi-Fi / kabel USB ADB reverse dan pastikan server Laravel berjalan.',
      );
    }
    if (e is TimeoutException) {
      return const ApiResponse(
        isSuccess: false,
        errorType: ApiErrorType.timeout,
        message:
            'Koneksi ke server melebihi batas waktu (Timeout). '
            'Silakan periksa koneksi jaringan lalu coba lagi.',
      );
    }
    if (e is http.ClientException) {
      return ApiResponse(
        isSuccess: false,
        errorType: ApiErrorType.networkOffline,
        message:
            'Koneksi jaringan terganggu atau server menolak koneksi (${e.message}).',
      );
    }
    return ApiResponse(
      isSuccess: false,
      errorType: ApiErrorType.unknown,
      message: 'Terjadi kesalahan tidak terduga saat memproses permintaan.',
    );
  }

  ApiErrorType _mapStatusToErrorType(int statusCode) {
    switch (statusCode) {
      case 401:
        return ApiErrorType.unauthorized;
      case 403:
        return ApiErrorType.forbidden;
      case 404:
        return ApiErrorType.notFound;
      case 415:
        return ApiErrorType.unsupportedMediaType;
      case 422:
        return ApiErrorType.validation;
      case 429:
        return ApiErrorType.rateLimited;
      default:
        if (statusCode >= 500) return ApiErrorType.serverError;
        return ApiErrorType.unknown;
    }
  }

  Map<String, List<String>> _parseFieldErrors(Map<String, dynamic>? jsonMap) {
    if (jsonMap == null || jsonMap['errors'] is! Map) return const {};
    final rawErrors = jsonMap['errors'] as Map;
    final parsed = <String, List<String>>{};
    rawErrors.forEach((key, value) {
      if (value is List) {
        parsed[key.toString()] = value.map((e) => e.toString()).toList();
      } else if (value != null) {
        parsed[key.toString()] = [value.toString()];
      }
    });
    return parsed;
  }

  List<String> _parseMissingFeatures(Map<String, dynamic>? jsonMap) {
    if (jsonMap == null || jsonMap['missing_features'] is! List) {
      return const [];
    }
    return (jsonMap['missing_features'] as List)
        .map((e) => e.toString())
        .toList();
  }

  List<Map<String, dynamic>> _parseRejectedItems(
    Map<String, dynamic>? jsonMap,
  ) {
    if (jsonMap == null || jsonMap['rejected'] is! List) return const [];
    return (jsonMap['rejected'] as List)
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  String _extractErrorMessage({
    required Map<String, dynamic>? jsonMap,
    required Map<String, List<String>> fieldErrors,
    required int statusCode,
    required Map<String, String> headers,
  }) {
    if (statusCode == 429) {
      final retryAfter = headers['retry-after'];
      if (retryAfter != null && retryAfter.trim().isNotEmpty) {
        return 'Terlalu banyak permintaan ke server. Silakan coba lagi dalam $retryAfter detik.';
      }
      return 'Terlalu banyak permintaan ke server (Rate Limit). Silakan tunggu beberapa saat lalu coba lagi.';
    }

    final rawMsg = jsonMap?['message']?.toString().trim();
    if (rawMsg != null && rawMsg.isNotEmpty) {
      // Pada 422 Laravel terkadang memberi message generik sementara detail ada di errors
      if (statusCode == 422 &&
          fieldErrors.isNotEmpty &&
          rawMsg.toLowerCase() == 'the given data was invalid.') {
        return fieldErrors.values.first.first;
      }
      return rawMsg;
    }

    if (fieldErrors.isNotEmpty) {
      return fieldErrors.values.first.first;
    }

    switch (statusCode) {
      case 401:
        return 'Sesi autentikasi tidak valid atau telah berakhir. Silakan login kembali.';
      case 403:
        return 'Akses ditolak. Anda tidak memiliki hak akses untuk tindakan ini (403).';
      case 404:
        return 'Data atau endpoint tidak ditemukan di server (404).';
      case 415:
        return 'Format file lampiran tidak didukung oleh server (415).';
      case 422:
        return 'Data yang dikirim tidak valid dan tidak dapat diproses (422).';
      default:
        if (statusCode >= 500) {
          return 'Terjadi kesalahan internal pada server backend (Status: $statusCode).';
        }
        return 'Permintaan gagal diproses server (Kode status: $statusCode).';
    }
  }
}
