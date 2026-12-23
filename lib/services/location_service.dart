import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// Klasifikasi alasan kegagalan perolehan/validasi koordinat GPS
enum GpsFailureType {
  none,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  mockLocationDetected,
  lowAccuracy,
  staleLocation,
  timeout,
  unknown,
}

/// Hasil pengecekan atau perolehan koordinat GPS beserta metadata keamanannya
class GpsResult {
  final bool isSuccess;
  final Position? position;
  final String? errorMessage;
  final GpsFailureType failureType;
  final bool isFromFallback;
  final double? accuracyMeters;
  final int? ageSeconds;

  const GpsResult._({
    required this.isSuccess,
    this.position,
    this.errorMessage,
    required this.failureType,
    this.isFromFallback = false,
    this.accuracyMeters,
    this.ageSeconds,
  });

  factory GpsResult.success(
    Position position, {
    bool isFromFallback = false,
    int? ageSeconds,
  }) {
    return GpsResult._(
      isSuccess: true,
      position: position,
      failureType: GpsFailureType.none,
      isFromFallback: isFromFallback,
      accuracyMeters: position.accuracy,
      ageSeconds: ageSeconds,
    );
  }

  factory GpsResult.failure(
    String message, {
    GpsFailureType failureType = GpsFailureType.unknown,
    double? accuracyMeters,
    int? ageSeconds,
  }) {
    return GpsResult._(
      isSuccess: false,
      errorMessage: message,
      failureType: failureType,
      accuracyMeters: accuracyMeters,
      ageSeconds: ageSeconds,
    );
  }

  bool get requiresAppSettings =>
      failureType == GpsFailureType.permissionDeniedForever;
  bool get requiresLocationSettings =>
      failureType == GpsFailureType.serviceDisabled;
  bool get isMockDetected => failureType == GpsFailureType.mockLocationDetected;
}

/// Service untuk menangani sensor GPS perangkat, izin lokasi, dan validasi keamanan presensi.
///
/// Pengamanan Tahap 6C.1:
/// - Deteksi mock location / Fake GPS (`position.isMocked`)
/// - Validasi akurasi koordinat (`accuracy <= maxAcceptableAccuracyMeters`)
/// - Validasi usia koordinat pada fallback `getLastKnownPosition()` (`age <= maxLastKnownAge`)
/// - Penanganan eksplisit `serviceDisabled`, `denied`, & `deniedForever` (+ `openAppSettings`)
class LocationService {
  /// Batas maksimum akurasi GPS yang masih dapat diterima untuk presensi (meter)
  static const double defaultMaxAccuracyMeters = 100.0;

  /// Batas maksimum usia koordinat fallback `getLastKnownPosition`
  static const Duration defaultMaxLastKnownAge = Duration(minutes: 2);

  /// Toleransi selisih jam perangkat ke depan saat memeriksa timestamp fallback
  static const Duration _maxFutureClockSkew = Duration(minutes: 2);

  final double maxAcceptableAccuracyMeters;
  final Duration maxLastKnownAge;
  final Duration positionTimeout;

  const LocationService({
    this.maxAcceptableAccuracyMeters = defaultMaxAccuracyMeters,
    this.maxLastKnownAge = defaultMaxLastKnownAge,
    this.positionTimeout = const Duration(seconds: 15),
  });

  /// Memvalidasi keamanan & kelayakan koordinat GPS (mock location, usia fallback, dan akurasi).
  /// Dipisahkan sebagai metode murni agar dapat diuji secara deterministik lewat unit test.
  GpsResult validatePosition(
    Position position, {
    required bool isFromFallback,
    DateTime? now,
  }) {
    // 1. Deteksi Fake GPS / Mock Location
    if (position.isMocked) {
      return GpsResult.failure(
        'Terdeteksi penggunaan lokasi palsu (Fake GPS / Mock Location).\n'
        'Nonaktifkan aplikasi Fake GPS dan opsi Mock Location pada perangkat Anda, lalu coba kembali.',
        failureType: GpsFailureType.mockLocationDetected,
        accuracyMeters: position.accuracy,
      );
    }

    // 2. Validasi usia koordinat pada fallback getLastKnownPosition
    int? ageSeconds;
    if (isFromFallback) {
      final referenceNow = (now ?? DateTime.now()).toUtc();
      final posTime = position.timestamp.toUtc();
      final diff = referenceNow.difference(posTime);
      ageSeconds = diff.inSeconds;

      if (diff < -_maxFutureClockSkew || diff > maxLastKnownAge) {
        final minutesOld = diff.inMinutes.abs();
        return GpsResult.failure(
          'Koordinat GPS terakhir yang tersimpan sudah kedaluwarsa ($minutesOld menit lalu, batas maksimal ${maxLastKnownAge.inMinutes} menit).\n'
          'Pastikan sinyal GPS perangkat aktif di area terbuka agar posisi terkini dapat dikunci.',
          failureType: GpsFailureType.staleLocation,
          accuracyMeters: position.accuracy,
          ageSeconds: ageSeconds,
        );
      }
    }

    // 3. Validasi akurasi koordinat GPS
    final accuracy = position.accuracy;
    if (!accuracy.isFinite ||
        accuracy <= 0 ||
        accuracy > maxAcceptableAccuracyMeters) {
      final accuracyLabel = accuracy.isFinite && accuracy > 0
          ? '±${accuracy.toStringAsFixed(1)} meter'
          : 'tidak terbaca';
      return GpsResult.failure(
        'Akurasi sinyal GPS saat ini belum memadai ($accuracyLabel; batas maksimal ±${maxAcceptableAccuracyMeters.toStringAsFixed(0)} meter).\n'
        'Silakan berpindah ke area yang lebih terbuka dan tunggu beberapa detik sebelum mencoba lagi.',
        failureType: GpsFailureType.lowAccuracy,
        accuracyMeters: accuracy.isFinite ? accuracy : null,
        ageSeconds: ageSeconds,
      );
    }

    return GpsResult.success(
      position,
      isFromFallback: isFromFallback,
      ageSeconds: ageSeconds,
    );
  }

  /// Memeriksa status izin lokasi, mengambil koordinat GPS terkini perangkat,
  /// dan memvalidasi mock location, akurasi, serta usia koordinat fallback.
  Future<GpsResult> getCurrentLocation() async {
    try {
      // 1. Periksa apakah layanan GPS / Location Service aktif di perangkat
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return GpsResult.failure(
          'Layanan GPS perangkat belum aktif.\n'
          'Silakan aktifkan GPS (Lokasi) pada pengaturan perangkat Anda, lalu coba lagi.',
          failureType: GpsFailureType.serviceDisabled,
        );
      }

      // 2. Periksa status izin lokasi aplikasi
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return GpsResult.failure(
            'Izin akses lokasi ditolak.\n'
            'Aplikasi memerlukan izin GPS untuk memvalidasi posisi presensi Anda.',
            failureType: GpsFailureType.permissionDenied,
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return GpsResult.failure(
          'Izin akses lokasi ditolak secara permanen.\n'
          'Buka Pengaturan Aplikasi > Izin > Lokasi, lalu pilih "Izinkan saat aplikasi digunakan".',
          failureType: GpsFailureType.permissionDeniedForever,
        );
      }

      // 3. Ambil koordinat GPS dengan akurasi tinggi
      final locationSettings = LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: positionTimeout,
      );

      final position = await Geolocator.getCurrentPosition(
        locationSettings: locationSettings,
      );

      return validatePosition(position, isFromFallback: false);
    } on TimeoutException catch (_) {
      // Fallback: coba ambil last known position, TETAP wajib lolos validasi mock, usia, & akurasi
      try {
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null) {
          return validatePosition(lastKnown, isFromFallback: true);
        }
      } catch (_) {}

      return GpsResult.failure(
        'Batas waktu pencarian koordinat GPS habis (GPS Timeout).\n'
        'Pastikan Anda berada di area dengan visibilitas sinyal GPS yang memadai.',
        failureType: GpsFailureType.timeout,
      );
    } catch (e) {
      return GpsResult.failure(
        'Gagal mengambil koordinat GPS: $e',
        failureType: GpsFailureType.unknown,
      );
    }
  }

  /// Membuka pengaturan aplikasi di sistem jika izin ditolak permanen (`deniedForever`)
  Future<bool> openAppSettings() async {
    return await Geolocator.openAppSettings();
  }

  /// Membuka pengaturan lokasi perangkat jika GPS mati (`serviceDisabled`)
  Future<bool> openLocationSettings() async {
    return await Geolocator.openLocationSettings();
  }
}
