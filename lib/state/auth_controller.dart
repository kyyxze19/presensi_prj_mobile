import 'package:flutter/foundation.dart';

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/token_storage_service.dart';

/// Status autentikasi global aplikasi
enum AuthStatus {
  checking, // Sedang memeriksa sesi token di startup
  authenticated, // Token valid dan profil user tersedia
  unauthenticated, // Belum login atau sesi telah dicabut/kadaluarsa
  offlineWithToken, // Token lokal masih ada, tetapi server tidak dapat dijangkau
}

/// Controller Autentikasi & RBAC terpusat berbasis ChangeNotifier (Provider).
///
/// Tanggung jawab:
/// - Memuat custom Base URL tanpa menimpa IP custom pengguna
/// - Validasi sesi startup via GET /api/user & GET /api/profile
/// - Login via POST /api/login
/// - Logout resmi via POST /api/logout + hapus token lokal
/// - Force logout otomatis ketika ApiClient menerima HTTP 401 / akun tidak aktif
/// - Membedakan koneksi offline (token dipertahankan) vs token tidak valid (token dihapus)
/// - Menyediakan helper RBAC eksplisit (`isAdmin`, `isHr`, `isKaryawan`, `hasKnownRole`)
class AuthController extends ChangeNotifier {
  late final TokenStorageService _tokenStorage;
  late final ApiClient _apiClient;
  late final AuthService _authService;

  AuthStatus _status = AuthStatus.checking;
  UserModel? _currentUser;
  String? _sessionNotice;
  String? _offlineErrorMessage;
  bool _isBusy = false;

  AuthController({
    TokenStorageService? tokenStorage,
    ApiClient? apiClient,
    AuthService? authService,
  }) {
    _tokenStorage = tokenStorage ?? TokenStorageService();
    _apiClient = apiClient ?? ApiClient(tokenStorage: _tokenStorage);
    _authService =
        authService ??
        AuthService(tokenStorage: _tokenStorage, apiClient: _apiClient);
    _apiClient.onUnauthorized = handleUnauthorized;
  }

  ApiClient get apiClient => _apiClient;
  TokenStorageService get tokenStorage => _tokenStorage;
  AuthService get authService => _authService;

  AuthStatus get status => _status;
  UserModel? get currentUser => _currentUser;
  String? get sessionNotice => _sessionNotice;
  String? get offlineErrorMessage => _offlineErrorMessage;
  bool get isBusy => _isBusy;

  // Helper RBAC eksplisit (TIDAK pernah fallback `else = karyawan`)
  bool get isAdmin => _currentUser?.isAdmin ?? false;
  bool get isHr => _currentUser?.isHr ?? false;
  bool get isKaryawan => _currentUser?.isKaryawan ?? false;
  bool get hasKnownRole => _currentUser?.hasKnownRole ?? false;
  AppRole get currentRole => _currentUser?.appRole ?? AppRole.unknown;

  /// Mengambil dan menghapus pesan notifikasi sesi sekali baca (untuk SnackBar / banner)
  String? consumeSessionNotice() {
    final msg = _sessionNotice;
    _sessionNotice = null;
    return msg;
  }

  /// Inisialisasi startup: muat Base URL tersimpan (TANPA menimpa IP custom!),
  /// lalu periksa validitas sesi token.
  Future<void> initialize() async {
    _status = AuthStatus.checking;
    _offlineErrorMessage = null;
    notifyListeners();

    await loadSavedBaseUrl();

    final check = await _authService.checkSession();
    switch (check.outcome) {
      case SessionCheckOutcome.valid:
        _currentUser = check.user;
        _status = AuthStatus.authenticated;
        break;
      case SessionCheckOutcome.noToken:
        _currentUser = null;
        _status = AuthStatus.unauthenticated;
        break;
      case SessionCheckOutcome.invalidSession:
        _currentUser = null;
        _sessionNotice =
            check.message ?? 'Sesi login Anda tidak valid atau telah berakhir.';
        _status = AuthStatus.unauthenticated;
        break;
      case SessionCheckOutcome.offline:
      case SessionCheckOutcome.serverError:
        // PENTING: JANGAN hapus token lokal hanya karena server tidak dapat dijangkau!
        _currentUser = null;
        _offlineErrorMessage =
            check.message ??
            'Tidak dapat terhubung ke server (${ApiConfig.baseUrl}). Token sesi Anda tetap tersimpan.';
        _status = AuthStatus.offlineWithToken;
        break;
    }

    notifyListeners();
  }

  /// Memuat custom Base URL dari secure storage secara aman tanpa menimpa IP 192.168.* milik pengguna.
  Future<void> loadSavedBaseUrl() async {
    final savedUrl = await _tokenStorage.getCustomBaseUrl();
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      ApiConfig.baseUrl = ApiConfig.normalizeBaseUrl(savedUrl);
    } else {
      ApiConfig.baseUrl = ApiConfig.defaultBaseUrl;
    }
  }

  /// Menyimpan Base URL baru pilihan pengguna ke secure storage & konfigurasi aktif.
  Future<void> updateBaseUrl(String newUrl) async {
    final normalized = ApiConfig.normalizeBaseUrl(newUrl);
    if (normalized.isEmpty) return;
    ApiConfig.baseUrl = normalized;
    await _tokenStorage.saveCustomBaseUrl(normalized);
    notifyListeners();
  }

  /// Login pengguna melalui `POST /api/login`
  Future<AuthResult> login({
    required String username,
    required String password,
  }) async {
    _isBusy = true;
    _sessionNotice = null;
    notifyListeners();

    final result = await _authService.login(
      username: username,
      password: password,
    );

    _isBusy = false;
    if (result.isSuccess && result.user != null) {
      _currentUser = result.user;
      _offlineErrorMessage = null;
      _status = AuthStatus.authenticated;
    }
    notifyListeners();
    return result;
  }

  /// Menyimpan user hasil login langsung tanpa request ulang ke server
  void setAuthenticatedUser(UserModel user) {
    _currentUser = user;
    _offlineErrorMessage = null;
    _sessionNotice = null;
    _status = AuthStatus.authenticated;
    notifyListeners();
  }

  /// Menyegarkan profil pengguna aktif via `GET /api/profile`
  Future<bool> refreshProfile() async {
    if (_currentUser == null) return false;
    final profile = await _authService.fetchDetailedProfile();
    if (profile != null) {
      _currentUser = _currentUser!.mergeProfile(profile);
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Memperbarui password akun aktif melalui `PUT /api/profile/password`.
  /// Sesi login saat ini tetap dipertahankan apabila berhasil (sesuai kontrak backend).
  Future<ChangePasswordResult> changePassword({
    required String currentPassword,
    required String newPassword,
    required String newPasswordConfirmation,
  }) async {
    return _authService.updatePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      newPasswordConfirmation: newPasswordConfirmation,
    );
  }

  /// Logout resmi melalui `POST /api/logout` + hapus token lokal
  Future<LogoutResult> logout() async {
    _isBusy = true;
    notifyListeners();

    final result = await _authService.logout();

    _isBusy = false;
    _currentUser = null;
    _offlineErrorMessage = null;
    _sessionNotice = result.message;
    _status = AuthStatus.unauthenticated;
    notifyListeners();
    return result;
  }

  /// Force logout ketika server mengembalikan HTTP 401 (token invalid/expired) atau akun dinonaktifkan.
  Future<void> handleUnauthorized(String reason) async {
    await _tokenStorage.deleteToken();
    _currentUser = null;
    _offlineErrorMessage = null;
    _sessionNotice = reason.isNotEmpty
        ? reason
        : 'Sesi Anda telah berakhir. Silakan login kembali.';
    _status = AuthStatus.unauthenticated;
    notifyListeners();
  }
}
