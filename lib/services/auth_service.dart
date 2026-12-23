import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../models/user_model.dart';
import 'token_storage_service.dart';

/// Hasil dari operasi login
class AuthResult {
  final bool isSuccess;
  final String? message;
  final UserModel? user;
  final int? statusCode;
  final ApiErrorType errorType;

  const AuthResult._({
    required this.isSuccess,
    this.message,
    this.user,
    this.statusCode,
    this.errorType = ApiErrorType.none,
  });

  factory AuthResult.success(UserModel user, {String? message}) {
    return AuthResult._(
      isSuccess: true,
      user: user,
      message: message ?? 'Login berhasil.',
      statusCode: 200,
    );
  }

  factory AuthResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
  }) {
    return AuthResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
    );
  }
}

/// Hasil pengecekan sesi startup (membedakan token tidak valid vs koneksi offline!)
enum SessionCheckOutcome {
  noToken,
  valid,
  invalidSession, // HTTP 401 / akun nonaktif -> token lokal dihapus
  offline, // Koneksi gagal / timeout -> token lokal TIDAK dihapus
  serverError, // HTTP 500+ -> token lokal TIDAK dihapus
}

class SessionCheckResult {
  final SessionCheckOutcome outcome;
  final UserModel? user;
  final String? message;

  const SessionCheckResult({required this.outcome, this.user, this.message});
}

/// Hasil operasi logout (POST /api/logout + hapus token lokal)
class LogoutResult {
  final bool serverRevoked;
  final String message;

  const LogoutResult({required this.serverRevoked, required this.message});
}

/// Validator ubah password selaras dengan kontrak `AuthController@updatePassword` Laravel:
/// - `current_password`: required, string
/// - `new_password`: required, string, min:6, confirmed (`new_password_confirmation`)
class PasswordChangeValidator {
  const PasswordChangeValidator._();

  static const int minPasswordLength = 6;

  static String? validateCurrentPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password lama wajib diisi.';
    }
    return null;
  }

  static String? validateNewPassword(String? value, {String? currentPassword}) {
    if (value == null || value.isEmpty) {
      return 'Password baru wajib diisi.';
    }
    if (value.length < minPasswordLength) {
      return 'Password baru minimal $minPasswordLength karakter.';
    }
    if (currentPassword != null &&
        currentPassword.isNotEmpty &&
        value == currentPassword) {
      return 'Password baru harus berbeda dari password lama.';
    }
    return null;
  }

  static String? validateConfirmPassword(
    String? value, {
    required String newPassword,
  }) {
    if (value == null || value.isEmpty) {
      return 'Konfirmasi password baru wajib diisi.';
    }
    if (value != newPassword) {
      return 'Konfirmasi password tidak cocok dengan password baru.';
    }
    return null;
  }
}

/// Hasil operasi ubah password (`PUT /api/profile/password`).
class ChangePasswordResult {
  final bool isSuccess;
  final String message;
  final int? statusCode;
  final ApiErrorType errorType;
  final Map<String, List<String>> fieldErrors;

  const ChangePasswordResult._({
    required this.isSuccess,
    required this.message,
    this.statusCode,
    this.errorType = ApiErrorType.none,
    this.fieldErrors = const {},
  });

  factory ChangePasswordResult.success(String message) {
    return ChangePasswordResult._(
      isSuccess: true,
      message: message,
      statusCode: 200,
      errorType: ApiErrorType.none,
    );
  }

  factory ChangePasswordResult.failure(
    String message, {
    int? statusCode,
    ApiErrorType errorType = ApiErrorType.unknown,
    Map<String, List<String>> fieldErrors = const {},
  }) {
    return ChangePasswordResult._(
      isSuccess: false,
      message: message,
      statusCode: statusCode,
      errorType: errorType,
      fieldErrors: fieldErrors,
    );
  }
}

/// Service untuk menangani alur autentikasi dengan backend Laravel Sanctum
class AuthService {
  final TokenStorageService _tokenStorage;
  final ApiClient _apiClient;

  AuthService({
    TokenStorageService? tokenStorage,
    http.Client? client,
    ApiClient? apiClient,
  }) : _tokenStorage = tokenStorage ?? TokenStorageService(),
       _apiClient =
           apiClient ??
           ApiClient(
             tokenStorage: tokenStorage ?? TokenStorageService(),
             httpClient: client,
           );

  /// Login ke endpoint `POST /api/login` (`throttle:5,1`)
  /// Keamanan: Parameter password dan token tidak dicetak ke konsol log.
  Future<AuthResult> login({
    required String username,
    required String password,
  }) async {
    final cleanUsername = username.trim();
    if (cleanUsername.isEmpty || password.isEmpty) {
      return AuthResult.failure(
        'Username dan password wajib diisi.',
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final res = await _apiClient.post(
      ApiConfig.loginUrl,
      body: {'username': cleanUsername, 'password': password},
      requiresAuth: false,
      triggerUnauthorizedCallback: false,
    );

    if (res.isSuccess && res.jsonMap != null) {
      final token = res.jsonMap!['token']?.toString();
      if (token == null || token.isEmpty) {
        return AuthResult.failure(
          'Respons server berhasil tetapi token Sanctum tidak ditemukan.',
          statusCode: res.statusCode,
          errorType: ApiErrorType.parseError,
        );
      }

      await _tokenStorage.saveToken(token);

      UserModel? user;
      if (res.jsonMap!['user'] is Map<String, dynamic>) {
        user = UserModel.fromJson(res.jsonMap!['user'] as Map<String, dynamic>);
      } else {
        user = await fetchUserProfile();
      }

      if (user == null) {
        return AuthResult.failure(
          'Token berhasil disimpan namun gagal memuat profil pengguna dari GET /api/user.',
          statusCode: res.statusCode,
        );
      }

      // Perkaya data profil dari GET /api/profile secara opsional (non-fatal jika gagal)
      final enriched = await fetchDetailedProfile();
      if (enriched != null) {
        user = user.mergeProfile(enriched);
      }

      return AuthResult.success(user, message: res.message);
    }

    return AuthResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
    );
  }

  /// Memvalidasi sesi token yang tersimpan via `GET /api/user` + `GET /api/profile`.
  ///
  /// PENTING:
  /// - Hanya menghapus token lokal jika server secara eksplisit menolak sesi (`401` atau `403` akun tidak aktif).
  /// - TIDAK menghapus token lokal ketika perangkat offline / server timeout / error 500.
  Future<SessionCheckResult> checkSession() async {
    final hasToken = await _tokenStorage.hasToken();
    if (!hasToken) {
      return const SessionCheckResult(outcome: SessionCheckOutcome.noToken);
    }

    final res = await _apiClient.get(
      ApiConfig.userProfileUrl,
      requiresAuth: true,
      triggerUnauthorizedCallback: false,
    );

    if (res.isSuccess && res.jsonMap != null) {
      var user = UserModel.fromJson(res.jsonMap!);
      final enriched = await fetchDetailedProfile();
      if (enriched != null) {
        user = user.mergeProfile(enriched);
      }
      return SessionCheckResult(outcome: SessionCheckOutcome.valid, user: user);
    }

    if (res.isUnauthorized ||
        (res.isForbidden &&
            (res.message.toLowerCase().contains('tidak aktif') ||
                res.message.toLowerCase().contains('nonaktif')))) {
      await _tokenStorage.deleteToken();
      return SessionCheckResult(
        outcome: SessionCheckOutcome.invalidSession,
        message: res.message,
      );
    }

    if (res.isOfflineOrTimeout) {
      return SessionCheckResult(
        outcome: SessionCheckOutcome.offline,
        message: res.message,
      );
    }

    return SessionCheckResult(
      outcome: SessionCheckOutcome.serverError,
      message: res.message,
    );
  }

  /// Mengambil data user dasar via `GET /api/user` (kompatibel dengan caller lama).
  Future<UserModel?> fetchUserProfile() async {
    final result = await checkSession();
    return result.user;
  }

  /// Mengambil profil lengkap pengguna via `GET /api/profile`.
  Future<UserModel?> fetchDetailedProfile() async {
    final res = await _apiClient.get(
      ApiConfig.profileUrl,
      requiresAuth: true,
      triggerUnauthorizedCallback: false,
    );

    if (res.isSuccess && res.jsonMap != null) {
      return UserModel.fromProfileResponse(res.jsonMap!);
    }
    return null;
  }

  /// Memperbarui password akun melalui `PUT /api/profile/password`.
  ///
  /// Kontrak backend Laravel (`AuthController@updatePassword`):
  /// - Request body: `current_password`, `new_password`, `new_password_confirmation`
  /// - Aturan: `min:6`, `confirmed`, dan validasi hash password lama
  /// - Sesi saat ini tetap dipertahankan (backend hanya mencabut token perangkat lain).
  /// - Keamanan: Password tidak pernah dicetak ke log.
  Future<ChangePasswordResult> updatePassword({
    required String currentPassword,
    required String newPassword,
    required String newPasswordConfirmation,
  }) async {
    final currentErr = PasswordChangeValidator.validateCurrentPassword(
      currentPassword,
    );
    if (currentErr != null) {
      return ChangePasswordResult.failure(
        currentErr,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final newErr = PasswordChangeValidator.validateNewPassword(
      newPassword,
      currentPassword: currentPassword,
    );
    if (newErr != null) {
      return ChangePasswordResult.failure(
        newErr,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final confirmErr = PasswordChangeValidator.validateConfirmPassword(
      newPasswordConfirmation,
      newPassword: newPassword,
    );
    if (confirmErr != null) {
      return ChangePasswordResult.failure(
        confirmErr,
        statusCode: 422,
        errorType: ApiErrorType.validation,
      );
    }

    final res = await _apiClient.put(
      ApiConfig.updatePasswordUrl,
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
        'new_password_confirmation': newPasswordConfirmation,
      },
      requiresAuth: true,
      triggerUnauthorizedCallback: true,
    );

    if (res.isSuccess) {
      return ChangePasswordResult.success(res.message);
    }

    return ChangePasswordResult.failure(
      res.message,
      statusCode: res.statusCode,
      errorType: res.errorType,
      fieldErrors: res.fieldErrors,
    );
  }

  /// Logout resmi melalui `POST /api/logout` untuk mencabut token Sanctum di server,
  /// lalu selalu menghapus token lokal pada penyimpanan aman perangkat.
  Future<LogoutResult> logout() async {
    bool serverRevoked = false;
    String message = 'Logout berhasil.';

    try {
      final hasToken = await _tokenStorage.hasToken();
      if (hasToken) {
        final res = await _apiClient.post(
          ApiConfig.logoutUrl,
          requiresAuth: true,
          triggerUnauthorizedCallback: false,
        );
        if (res.isSuccess) {
          serverRevoked = true;
          message = res.message;
        } else if (res.isUnauthorized) {
          // Token memang sudah tidak berlaku di server
          serverRevoked = true;
          message = 'Sesi telah berakhir. Logout berhasil.';
        } else {
          message = 'Logout lokal berhasil (server tidak terjangkau untuk pencabutan token).';
        }
      }
    } finally {
      await _tokenStorage.deleteToken();
    }

    return LogoutResult(serverRevoked: serverRevoked, message: message);
  }
}
