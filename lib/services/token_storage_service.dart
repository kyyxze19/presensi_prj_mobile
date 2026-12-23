import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Service untuk menyimpan dan mengelola token autentikasi Laravel Sanctum secara aman
/// Menggunakan Android Keystore (encryptedSharedPreferences) pada Android dan Keychain pada iOS.
class TokenStorageService {
  static const String _keyToken = 'sanctum_auth_token';
  static const String _keyCustomBaseUrl = 'custom_base_url';

  final FlutterSecureStorage _storage;

  TokenStorageService({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: true),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  /// Menyimpan token Bearer Sanctum ke penyimpanan aman.
  /// CATATAN KEAMANAN: Nilai token tidak pernah dicetak (print/log).
  Future<void> saveToken(String token) async {
    await _storage.write(key: _keyToken, value: token);
  }

  /// Mengambil token Bearer Sanctum yang tersimpan.
  Future<String?> getToken() async {
    return await _storage.read(key: _keyToken);
  }

  /// Menghapus token dari penyimpanan lokal saat logout.
  Future<void> deleteToken() async {
    await _storage.delete(key: _keyToken);
  }

  /// Mengecek apakah ada token yang tersimpan di lokal.
  Future<bool> hasToken() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  /// Menyimpan custom base URL jika diubah oleh pengguna saat testing di HP fisik
  Future<void> saveCustomBaseUrl(String url) async {
    await _storage.write(key: _keyCustomBaseUrl, value: url);
  }

  /// Mengambil custom base URL yang tersimpan
  Future<String?> getCustomBaseUrl() async {
    return await _storage.read(key: _keyCustomBaseUrl);
  }
}
