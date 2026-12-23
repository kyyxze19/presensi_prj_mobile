import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../core/theme/app_theme.dart';
import '../models/attendance_model.dart';
import '../models/user_model.dart';
import '../models/work_location_model.dart';
import '../services/attendance_service.dart';
import '../services/attendance_summary_service.dart';
import '../services/classification_service.dart';
import '../services/location_service.dart';
import 'attendance_summary_screen.dart';
import 'classification_screen.dart';
import 'model_evaluation_screen.dart';

/// Halaman Dashboard Presensi Karyawan
/// Menangani visualisasi identitas karyawan, status presensi harian,
/// informasi geofence LBS kantor, dan proses Presensi Masuk berbasis GPS.
class DashboardScreen extends StatefulWidget {
  final UserModel user;
  final VoidCallback onLogout;
  final AttendanceService? attendanceService;
  final LocationService? locationService;
  final AttendanceSummaryService? attendanceSummaryService;
  final ClassificationService? classificationService;
  final bool embeddedInShell;

  const DashboardScreen({
    super.key,
    required this.user,
    required this.onLogout,
    this.attendanceService,
    this.locationService,
    this.attendanceSummaryService,
    this.classificationService,
    this.embeddedInShell = false,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late DateTime _currentTime;
  Timer? _timer;
  int _currentNavIndex = 0;

  late final AttendanceService _attendanceService;
  late final LocationService _locationService;

  List<WorkLocationModel> _workLocations = const [];
  WorkLocationModel? _workLocation;
  AttendanceModel? _todayAttendance;
  Position? _lastKnownPosition;
  double? _lastDistance;
  bool _isLoadingInitialData = true;
  String? _initialLoadError;

  // Token warna Modern Enterprise Clean UI terpusat
  static const Color primaryNavy = AppColors.primary;
  static const Color secondaryNavy = AppColors.primaryDark;
  static const Color accentGold = AppColors.primary;
  static const Color goldLight = AppColors.primarySoft;
  static const Color backgroundLight = AppColors.background;
  static const Color surfaceWhite = AppColors.surface;
  static const Color borderLight = AppColors.border;
  static const Color textDark = AppColors.textPrimary;
  static const Color textMuted = AppColors.textSecondary;

  @override
  void initState() {
    super.initState();
    _currentTime = DateTime.now();
    _attendanceService = widget.attendanceService ?? AttendanceService();
    _locationService = widget.locationService ?? LocationService();

    // Jam digital real-time
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _currentTime = DateTime.now();
        });
      }
    });

    _loadInitialData();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Memuat data lokasi kerja aktif (mendukung multi-lokasi) dan status presensi hari ini
  /// Menghindari silent failure dengan menampilkan pesan error bila request gagal.
  Future<void> _loadInitialData() async {
    final locationFuture = _attendanceService.fetchActiveWorkLocation();
    final attendanceFuture = _attendanceService.fetchTodayAttendance();

    final results = await Future.wait([locationFuture, attendanceFuture]);

    final primaryLocation = results[0] as WorkLocationModel?;
    final loadedLocations = _attendanceService.activeWorkLocations.isNotEmpty
        ? _attendanceService.activeWorkLocations
        : (primaryLocation != null
              ? [primaryLocation]
              : const <WorkLocationModel>[]);

    WorkLocationModel? selectedLocation = _workLocation;
    if (loadedLocations.isEmpty) {
      selectedLocation = null;
    } else if (selectedLocation == null ||
        !loadedLocations.any(
          (l) => l.idLocation == selectedLocation!.idLocation,
        )) {
      selectedLocation = loadedLocations.first;
    } else {
      selectedLocation = loadedLocations.firstWhere(
        (l) => l.idLocation == selectedLocation!.idLocation,
      );
    }

    final locError = _attendanceService.lastLocationError;
    final attError = _attendanceService.lastAttendanceError;
    final combinedError = locError ?? attError;

    if (!mounted) return;
    setState(() {
      _workLocations = loadedLocations;
      _workLocation = selectedLocation;
      _todayAttendance = results[1] as AttendanceModel?;
      _initialLoadError = combinedError;
      _isLoadingInitialData = false;
    });
  }

  String _getGreeting() {
    final hour = _currentTime.hour;
    if (hour >= 4 && hour < 11) {
      return 'Selamat Pagi';
    } else if (hour >= 11 && hour < 15) {
      return 'Selamat Siang';
    } else if (hour >= 15 && hour < 18) {
      return 'Selamat Sore';
    } else {
      return 'Selamat Malam';
    }
  }

  String _formatIndonesianDate(DateTime dt) {
    const days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    final dayName = days[dt.weekday - 1];
    final monthName = months[dt.month - 1];
    return '$dayName, ${dt.day} $monthName ${dt.year}';
  }

  String _formatTwoDigits(int n) => n.toString().padLeft(2, '0');

  /// Dialog konfirmasi logout lokal
  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Text(
              'Keluar Akun',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari aplikasi? Sesi token lokal Anda akan dihapus dari perangkat.',
          style: TextStyle(fontSize: 13, color: textDark),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.onLogout();
            },
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
  }

  /// Memproses Presensi Masuk berbasis GPS (LBS)
  Future<void> _handlePresensiMasuk() async {
    // 1. Validasi role: hanya role karyawan aktif dengan id_employee yang diizinkan presensi
    if (!widget.user.isKaryawan || widget.user.idEmployee == null) {
      _showSimpleAlertDialog(
        title: 'Presensi Ditolak',
        icon: Icons.shield_outlined,
        iconColor: const Color(0xFFDC2626),
        message:
            'Akun Anda (${widget.user.username} • ${widget.user.roleDisplayLabel}) tidak memiliki hak presensi karyawan. '
            'Presensi masuk hanya dapat dilakukan oleh akun dengan role karyawan aktif.',
      );
      return;
    }

    // 2. Periksa apakah sudah melakukan presensi masuk hari ini
    if (_todayAttendance != null && _todayAttendance!.waktuMasuk != null) {
      _showSimpleAlertDialog(
        title: 'Presensi Sudah Tercatat',
        icon: Icons.info_outline,
        iconColor: const Color(0xFF2563EB),
        message:
            'Anda sudah melakukan presensi masuk hari ini pada pukul ${_todayAttendance!.formattedJamMasuk}.\n\n'
            'Status kehadiran: ${_todayAttendance!.statusKehadiran}.',
      );
      return;
    }

    // Tampilkan modal progress loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          content: const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: primaryNavy,
                  ),
                ),
                SizedBox(width: 18),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Memproses Presensi Masuk',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: primaryNavy,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Mengunci koordinat GPS & memvalidasi radius kantor...',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // 3. Pastikan data lokasi kantor tersedia
    var location = _workLocation;
    if (location == null) {
      location = await _attendanceService.fetchActiveWorkLocation();
      if (!mounted) return;
      if (location != null) {
        setState(() {
          _workLocation = location;
        });
      }
    }

    if (location == null) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Tutup loading
      _showSimpleAlertDialog(
        title: 'Gagal Memuat Lokasi',
        icon: Icons.location_off_rounded,
        iconColor: const Color(0xFFDC2626),
        message: _attendanceService.lastLocationError ?? 'Tidak dapat mengambil titik lokasi kerja dari server backend. Periksa koneksi internet atau server.',
      );
      return;
    }

    // 4. Ambil koordinat GPS perangkat (termasuk validasi mock, akurasi, & usia fallback)
    final gpsResult = await _locationService.getCurrentLocation();
    if (!mounted) return;
    if (!gpsResult.isSuccess || gpsResult.position == null) {
      Navigator.of(context).pop(); // Tutup loading
      _showGpsErrorDialog(gpsResult);
      return;
    }

    final pos = gpsResult.position!;

    // 5. Validasi koordinat GPS ke endpoint POST /api/locations/validate
    final valResult = await _attendanceService.validateLocation(
      idLocation: location.idLocation,
      latitude: pos.latitude,
      longitude: pos.longitude,
    );
    if (!mounted) return;

    if (!valResult.isSuccess) {
      Navigator.of(context).pop(); // Tutup loading
      _showSimpleAlertDialog(
        title: valResult.statusCode == 403
            ? 'Akses Ditolak (403)'
            : 'Validasi Lokasi Gagal',
        icon: Icons.error_outline_rounded,
        iconColor: const Color(0xFFDC2626),
        message: valResult.message,
      );
      return;
    }

    // 6. Tolak proses presensi jika berada di luar radius
    if (!valResult.dalamRadius) {
      Navigator.of(context).pop(); // Tutup loading
      _showOutOfRadiusDialog(
        jarakMeter: valResult.jarakMeter,
        radiusMeter: valResult.radiusMeter,
        namaLokasi: valResult.namaLokasi,
        currentLat: pos.latitude,
        currentLng: pos.longitude,
      );
      return;
    }

    // 7. Kirim data presensi masuk ke endpoint POST /api/attendances/check-in
    final checkInResult = await _attendanceService.submitCheckIn(
      idLocation: location.idLocation,
      latitude: pos.latitude,
      longitude: pos.longitude,
    );
    if (!mounted) return;

    Navigator.of(context).pop(); // Tutup loading

    if (checkInResult.isSuccess && checkInResult.attendance != null) {
      setState(() {
        _todayAttendance = checkInResult.attendance;
        _lastKnownPosition = pos;
        _lastDistance = checkInResult.jarakMeter ?? valResult.jarakMeter;
        _initialLoadError = null;
      });

      _showCheckInSuccessDialog(
        attendance: checkInResult.attendance!,
        location: location,
        jarakMeter: checkInResult.jarakMeter ?? valResult.jarakMeter,
        radiusMeter: checkInResult.radiusMeter ?? valResult.radiusMeter,
        latitude: pos.latitude,
        longitude: pos.longitude,
      );
    } else {
      _showSimpleAlertDialog(
        title: checkInResult.statusCode == 403
            ? 'Akses Ditolak (403)'
            : 'Presensi Masuk Gagal',
        icon: Icons.cancel_outlined,
        iconColor: const Color(0xFFDC2626),
        message: checkInResult.message,
      );
    }
  }

  /// Dialog ketika GPS bermasalah (mati / izin ditolak / deniedForever / Fake GPS / akurasi rendah / stale)
  void _showGpsErrorDialog(GpsResult gpsResult) {
    final failureType = gpsResult.failureType;
    final message =
        gpsResult.errorMessage ?? 'Gagal mengambil koordinat GPS perangkat.';

    String title;
    IconData icon;
    Color iconColor = const Color(0xFFDC2626);

    switch (failureType) {
      case GpsFailureType.serviceDisabled:
        title = 'GPS Perangkat Nonaktif';
        icon = Icons.location_disabled_rounded;
        break;
      case GpsFailureType.permissionDenied:
        title = 'Izin Lokasi Ditolak';
        icon = Icons.location_off_rounded;
        break;
      case GpsFailureType.permissionDeniedForever:
        title = 'Izin Lokasi Ditolak Permanen';
        icon = Icons.app_settings_alt_rounded;
        break;
      case GpsFailureType.mockLocationDetected:
        title = 'Fake GPS Terdeteksi';
        icon = Icons.gpp_bad_rounded;
        break;
      case GpsFailureType.lowAccuracy:
        title = 'Akurasi GPS Belum Memadai';
        icon = Icons.gps_not_fixed_rounded;
        iconColor = const Color(0xFFD97706);
        break;
      case GpsFailureType.staleLocation:
        title = 'Koordinat GPS Kedaluwarsa';
        icon = Icons.update_disabled_rounded;
        iconColor = const Color(0xFFD97706);
        break;
      case GpsFailureType.timeout:
        title = 'Sinyal GPS Timeout';
        icon = Icons.gps_off_rounded;
        iconColor = const Color(0xFFD97706);
        break;
      case GpsFailureType.none:
      case GpsFailureType.unknown:
        title = 'Kendala Sensor GPS';
        icon = Icons.location_disabled_rounded;
        break;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(icon, color: iconColor, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: primaryNavy,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 13, color: textDark, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              (gpsResult.requiresAppSettings ||
                      gpsResult.requiresLocationSettings)
                  ? 'Batal'
                  : 'Mengerti',
            ),
          ),
          if (gpsResult.requiresAppSettings)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: primaryNavy),
              onPressed: () {
                Navigator.of(ctx).pop();
                _locationService.openAppSettings();
              },
              child: const Text('Buka Pengaturan Aplikasi'),
            )
          else if (gpsResult.requiresLocationSettings)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: primaryNavy),
              onPressed: () {
                Navigator.of(ctx).pop();
                _locationService.openLocationSettings();
              },
              child: const Text('Buka Pengaturan GPS'),
            ),
        ],
      ),
    );
  }

  /// Dialog penolakan presensi saat berada di luar radius kantor
  void _showOutOfRadiusDialog({
    required double jarakMeter,
    required int radiusMeter,
    required String namaLokasi,
    required double currentLat,
    required double currentLng,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(
              Icons.location_off_rounded,
              color: Color(0xFFDC2626),
              size: 26,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Di Luar Radius Kantor',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: primaryNavy,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Color(0xFFDC2626),
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Jarak Anda: ${jarakMeter.toStringAsFixed(1)} meter dari kantor.',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Color(0xFF991B1B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Presensi masuk ditolak karena batas radius kantor "$namaLokasi" adalah maksimal $radiusMeter meter. '
              'Silakan mendekat ke area kantor untuk melakukan presensi.',
              style: const TextStyle(
                fontSize: 13,
                color: textDark,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Koordinat Anda saat ini:\n${currentLat.toStringAsFixed(6)}, ${currentLng.toStringAsFixed(6)}',
              style: const TextStyle(fontSize: 11, color: textMuted),
            ),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: primaryNavy),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  /// Dialog sukses setelah presensi masuk benar-benar tercatat di database MySQL
  void _showCheckInSuccessDialog({
    required AttendanceModel attendance,
    required WorkLocationModel location,
    required double jarakMeter,
    required int radiusMeter,
    required double latitude,
    required double longitude,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 10,
        ),
        actionsPadding: const EdgeInsets.all(16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF047857),
                size: 28,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Presensi Berhasil!',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy,
                    ),
                  ),
                  Text(
                    'Tersimpan di database MySQL',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF047857),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: backgroundLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderLight),
              ),
              child: Column(
                children: [
                  _buildSuccessRow(
                    'Jam Masuk',
                    attendance.formattedJamMasuk,
                    isBold: true,
                  ),
                  const Divider(height: 14),
                  _buildSuccessRow(
                    'Status Kehadiran',
                    attendance.statusKehadiran,
                    valueColor: attendance.statusKehadiran == 'Hadir'
                        ? const Color(0xFF047857)
                        : const Color(0xFFD97706),
                    isBold: true,
                  ),
                  const Divider(height: 14),
                  _buildSuccessRow('Lokasi Kantor', location.namaLokasi),
                  const Divider(height: 14),
                  _buildSuccessRow(
                    'Jarak GPS',
                    '${jarakMeter.toStringAsFixed(1)} m (Maks. $radiusMeter m)',
                  ),
                  const Divider(height: 14),
                  _buildSuccessRow(
                    'Koordinat',
                    '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}',
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: primaryNavy),
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Selesai'),
            ),
          ),
        ],
      ),
    );
  }

  /// Memproses Presensi Pulang berbasis GPS (LBS)
  Future<void> _handlePresensiPulang() async {
    // 1. Validasi role: hanya role karyawan aktif dengan id_employee yang diizinkan presensi
    if (!widget.user.isKaryawan || widget.user.idEmployee == null) {
      _showSimpleAlertDialog(
        title: 'Presensi Ditolak',
        icon: Icons.shield_outlined,
        iconColor: const Color(0xFFDC2626),
        message:
            'Akun Anda (${widget.user.username} • ${widget.user.roleDisplayLabel}) tidak memiliki hak presensi karyawan. '
            'Presensi pulang hanya dapat dilakukan oleh akun dengan role karyawan aktif.',
      );
      return;
    }

    // 2. Periksa apakah sudah melakukan presensi masuk hari ini
    if (_todayAttendance == null || _todayAttendance!.waktuMasuk == null) {
      _showSimpleAlertDialog(
        title: 'Belum Presensi Masuk',
        icon: Icons.warning_amber_rounded,
        iconColor: const Color(0xFFD97706),
        message:
            'Anda belum melakukan presensi masuk untuk hari ini.\n\n'
            'Silakan lakukan presensi masuk terlebih dahulu sebelum dapat mencatat presensi pulang.',
      );
      return;
    }

    // 3. Periksa apakah sudah melakukan presensi pulang hari ini
    if (_todayAttendance!.waktuPulang != null) {
      _showSimpleAlertDialog(
        title: 'Presensi Pulang Sudah Tercatat',
        icon: Icons.info_outline,
        iconColor: const Color(0xFF2563EB),
        message:
            'Anda sudah mencatat presensi pulang hari ini pada pukul ${_todayAttendance!.formattedJamPulang}.\n\n'
            'Total durasi kerja hari ini: ${_todayAttendance!.formattedDurasiKerja}.',
      );
      return;
    }

    // Tampilkan modal progress loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          content: const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: Color(0xFFD97706),
                  ),
                ),
                SizedBox(width: 18),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Memproses Presensi Pulang',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: primaryNavy,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Mengunci koordinat GPS & memvalidasi radius kantor...',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // 4. Pastikan data lokasi kantor tersedia
    var location = _workLocation;
    if (location == null) {
      location = await _attendanceService.fetchActiveWorkLocation();
      if (!mounted) return;
      if (location != null) {
        setState(() {
          _workLocation = location;
        });
      }
    }

    if (location == null) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Tutup loading
      _showSimpleAlertDialog(
        title: 'Gagal Memuat Lokasi',
        icon: Icons.location_off_rounded,
        iconColor: const Color(0xFFDC2626),
        message: _attendanceService.lastLocationError ?? 'Tidak dapat mengambil titik lokasi kerja dari server backend. Periksa koneksi internet atau server.',
      );
      return;
    }

    // 5. Ambil koordinat GPS perangkat (termasuk validasi mock, akurasi, & usia fallback)
    final gpsResult = await _locationService.getCurrentLocation();
    if (!mounted) return;
    if (!gpsResult.isSuccess || gpsResult.position == null) {
      Navigator.of(context).pop(); // Tutup loading
      _showGpsErrorDialog(gpsResult);
      return;
    }

    final pos = gpsResult.position!;

    // 6. Validasi koordinat GPS ke endpoint POST /api/locations/validate
    final valResult = await _attendanceService.validateLocation(
      idLocation: location.idLocation,
      latitude: pos.latitude,
      longitude: pos.longitude,
    );
    if (!mounted) return;

    if (!valResult.isSuccess) {
      Navigator.of(context).pop(); // Tutup loading
      _showSimpleAlertDialog(
        title: valResult.statusCode == 403
            ? 'Akses Ditolak (403)'
            : 'Validasi Lokasi Gagal',
        icon: Icons.error_outline_rounded,
        iconColor: const Color(0xFFDC2626),
        message: valResult.message,
      );
      return;
    }

    // 7. Tolak proses presensi jika berada di luar radius
    if (!valResult.dalamRadius) {
      Navigator.of(context).pop(); // Tutup loading
      _showOutOfRadiusDialog(
        jarakMeter: valResult.jarakMeter,
        radiusMeter: valResult.radiusMeter,
        namaLokasi: valResult.namaLokasi,
        currentLat: pos.latitude,
        currentLng: pos.longitude,
      );
      return;
    }

    // 8. Kirim data presensi pulang ke endpoint POST /api/attendances/check-out
    final checkOutResult = await _attendanceService.submitCheckOut(
      idLocation: location.idLocation,
      latitude: pos.latitude,
      longitude: pos.longitude,
    );
    if (!mounted) return;

    Navigator.of(context).pop(); // Tutup loading

    if (checkOutResult.isSuccess && checkOutResult.attendance != null) {
      setState(() {
        _todayAttendance = checkOutResult.attendance;
        _lastKnownPosition = pos;
        _lastDistance = checkOutResult.jarakMeter ?? valResult.jarakMeter;
        _initialLoadError = null;
      });

      _showCheckOutSuccessDialog(
        attendance: checkOutResult.attendance!,
        location: location,
        jarakMeter: checkOutResult.jarakMeter ?? valResult.jarakMeter,
        radiusMeter: checkOutResult.radiusMeter ?? valResult.radiusMeter,
        latitude: pos.latitude,
        longitude: pos.longitude,
      );

      // Sinkronkan ulang data dari backend
      _loadInitialData();
    } else {
      _showSimpleAlertDialog(
        title: checkOutResult.statusCode == 403
            ? 'Akses Ditolak (403)'
            : 'Presensi Pulang Gagal',
        icon: Icons.cancel_outlined,
        iconColor: const Color(0xFFDC2626),
        message: checkOutResult.message,
      );
    }
  }

  /// Dialog sukses setelah presensi pulang benar-benar tercatat di database MySQL
  void _showCheckOutSuccessDialog({
    required AttendanceModel attendance,
    required WorkLocationModel location,
    required double jarakMeter,
    required int radiusMeter,
    required double latitude,
    required double longitude,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 10,
        ),
        actionsPadding: const EdgeInsets.all(16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFFD97706),
                size: 28,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Presensi Pulang Berhasil!',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy,
                    ),
                  ),
                  Text(
                    'Tersimpan di database MySQL',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF047857),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: backgroundLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderLight),
              ),
              child: Column(
                children: [
                  _buildSuccessRow('Jam Masuk', attendance.formattedJamMasuk),
                  const Divider(height: 14),
                  _buildSuccessRow(
                    'Jam Pulang',
                    attendance.formattedJamPulang,
                    valueColor: const Color(0xFFD97706),
                    isBold: true,
                  ),
                  const Divider(height: 14),
                  _buildSuccessRow(
                    'Durasi Jam Kerja',
                    attendance.formattedDurasiKerja,
                    valueColor: const Color(0xFF047857),
                    isBold: true,
                  ),
                  const Divider(height: 14),
                  _buildSuccessRow('Lokasi Kantor', location.namaLokasi),
                  const Divider(height: 14),
                  _buildSuccessRow(
                    'Jarak GPS',
                    '${jarakMeter.toStringAsFixed(1)} m (Maks. $radiusMeter m)',
                  ),
                  const Divider(height: 14),
                  _buildSuccessRow(
                    'Koordinat',
                    '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}',
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: primaryNavy),
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Selesai'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessRow(
    String label,
    String value, {
    Color? valueColor,
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: textMuted)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              color: valueColor ?? primaryNavy,
            ),
          ),
        ),
      ],
    );
  }

  void _showSimpleAlertDialog({
    required String title,
    required IconData icon,
    required Color iconColor,
    required String message,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(icon, color: iconColor, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: primaryNavy),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _openAttendanceSummaryScreen() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => AttendanceSummaryScreen(
              user: widget.user,
              summaryService: widget.attendanceSummaryService,
              classificationService: widget.classificationService,
              attendanceService: _attendanceService,
            ),
          ),
        )
        .then((_) {
          if (mounted) {
            setState(() {
              _currentNavIndex = 0;
            });
          }
        });
  }

  void _openClassificationScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClassificationScreen(
          user: widget.user,
          classificationService: widget.classificationService,
          summaryService: widget.attendanceSummaryService,
        ),
      ),
    );
  }

  void _openModelEvaluationScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ModelEvaluationScreen(
          classificationService: widget.classificationService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final formattedTime =
        '${_formatTwoDigits(_currentTime.hour)}:${_formatTwoDigits(_currentTime.minute)}:${_formatTwoDigits(_currentTime.second)} WIB';
    final formattedDate = _formatIndonesianDate(_currentTime);

    final bool isAdmin = widget.user.isAdmin;
    final bool isHr = widget.user.isHr;
    final bool isKaryawan = widget.user.isKaryawan;
    final bool isCheckedIn =
        _todayAttendance != null && _todayAttendance!.waktuMasuk != null;
    final bool isCheckedOut =
        _todayAttendance != null && _todayAttendance!.waktuPulang != null;

    return Scaffold(
      backgroundColor: backgroundLight,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.primaryBorder, width: 1),
              ),
              child: const Icon(
                Icons.fingerprint_rounded,
                color: AppColors.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sistem Presensi Karyawan',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  Text(
                    'PT Prima Rama Jaya • LBS & Naïve Bayes',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w400,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Segarkan Data',
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppColors.textPrimary,
            ),
            onPressed: _loadInitialData,
          ),
          IconButton(
            tooltip: 'Keluar Akun (Logout)',
            icon: const Icon(Icons.logout_rounded, color: AppColors.danger),
            onPressed: _confirmLogout,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadInitialData,
          color: primaryNavy,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Banner Autentikasi Berhasil
                _buildAuthSuccessBanner(),
                const SizedBox(height: 12),

                if (_initialLoadError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 18,
                          color: Color(0xFFDC2626),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _initialLoadError!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _loadInitialData,
                          child: const Text(
                            'Coba Lagi',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Bagian 1: Sapaan Pengguna & Profil Nyata dari API
                _buildGreetingCard(),
                const SizedBox(height: 16),

                if (isAdmin) ...[
                  // Panel Manajemen Khusus Admin (Read-Only Monitoring, tanpa Presensi & tanpa Recalculate/Classify)
                  _buildAdminControlCard(
                    timeString: formattedTime,
                    dateString: formattedDate,
                  ),
                  const SizedBox(height: 16),
                ] else if (isHr) ...[
                  // Panel Khusus HR (Operasional Rekap, Klasifikasi, Evaluasi — tanpa Presensi)
                  _buildHrControlCard(
                    timeString: formattedTime,
                    dateString: formattedDate,
                  ),
                  const SizedBox(height: 16),
                ] else if (isKaryawan) ...[
                  // Bagian 2: Kartu Status Presensi Hari Ini (Khusus Karyawan)
                  _buildAttendanceStatusCard(
                    timeString: formattedTime,
                    dateString: formattedDate,
                    isCheckedIn: isCheckedIn,
                    isCheckedOut: isCheckedOut,
                  ),
                  const SizedBox(height: 16),

                  // Bagian 3: Tombol Aksi Utama (Presensi Masuk & Presensi Pulang — Khusus Karyawan)
                  _buildActionButtons(
                    context,
                    isCheckedIn: isCheckedIn,
                    isCheckedOut: isCheckedOut,
                  ),
                  const SizedBox(height: 16),
                ],

                // Bagian 4: Informasi Lokasi & LBS Kantor Real-Time
                _buildLocationInfoCard(),
                const SizedBox(height: 16),

                // Bagian 5: Modul AI Naïve Bayes
                _buildAiModuleCard(),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: widget.embeddedInShell
          ? null
          : NavigationBar(
              selectedIndex: _currentNavIndex,
              onDestinationSelected: (index) {
                setState(() {
                  _currentNavIndex = index;
                });
                if (index == 2) {
                  _showProfileSheet();
                } else if (index == 1) {
                  _openAttendanceSummaryScreen();
                }
              },
              backgroundColor: surfaceWhite,
              indicatorColor: goldLight,
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined, color: primaryNavy),
                  selectedIcon: Icon(Icons.dashboard, color: primaryNavy),
                  label: 'Beranda',
                ),
                NavigationDestination(
                  icon: const Icon(
                    Icons.calendar_month_outlined,
                    color: textMuted,
                  ),
                  selectedIcon: const Icon(
                    Icons.calendar_month,
                    color: primaryNavy,
                  ),
                  label: (isAdmin || isHr) ? 'Rekap' : 'Riwayat',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.person_outline, color: textMuted),
                  selectedIcon: Icon(Icons.person, color: primaryNavy),
                  label: 'Profil',
                ),
              ],
            ),
    );
  }

  void _showProfileSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: primaryNavy,
                  child: Text(
                    widget.user.username.isNotEmpty
                        ? widget.user.username[0].toUpperCase()
                        : 'U',
                    style: const TextStyle(
                      color: surfaceWhite,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.user.displayName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: primaryNavy,
                      ),
                    ),
                    Text(
                      'Role: ${widget.user.role.toUpperCase()}',
                      style: const TextStyle(fontSize: 12, color: textMuted),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.fingerprint, color: primaryNavy),
              title: const Text('ID Pengguna / ID Karyawan'),
              trailing: Text(
                '#${widget.user.idUser} / ${widget.user.idEmployee != null ? "#${widget.user.idEmployee}" : "Bukan Karyawan"}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.badge_outlined, color: primaryNavy),
              title: const Text('Status Akun'),
              trailing: Text(
                widget.user.statusUser ?? 'Aktif',
                style: const TextStyle(
                  color: Color(0xFF047857),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFDC2626),
                  side: const BorderSide(color: Color(0xFFFCA5A5)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Keluar dari Akun (Logout)'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _confirmLogout();
                },
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      if (mounted) {
        setState(() {
          _currentNavIndex = 0;
        });
      }
    });
  }

  Widget _buildAdminControlCard({
    required String timeString,
    required String dateString,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [primaryNavy, secondaryNavy],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: primaryNavy.withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ),
                child: const Text(
                  'PANEL ADMINISTRATOR',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.surface,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                timeString,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: surfaceWhite,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            dateString,
            style: const TextStyle(fontSize: 12, color: AppColors.primarySoft),
          ),
          const SizedBox(height: 12),
          const Text(
            'Akses Administrator: pantau rekapitulasi presensi & hasil klasifikasi (read-only) serta tinjau evaluasi model prototipe. '
            'Eksekusi hitung ulang rekap & klasifikasi dilakukan oleh role HR.',
            style: TextStyle(
              fontSize: 12,
              color: Color(0xFFE2E8F0),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  foregroundColor: AppColors.primary,
                ),
                icon: const Icon(Icons.summarize_outlined, size: 17),
                label: const Text(
                  'Monitoring Rekap',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                onPressed: _openAttendanceSummaryScreen,
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: surfaceWhite,
                  side: const BorderSide(color: Color(0xFF94A3B8)),
                ),
                icon: const Icon(Icons.psychology_rounded, size: 17),
                label: const Text(
                  'Hasil Klasifikasi',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: _openClassificationScreen,
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: surfaceWhite,
                  side: const BorderSide(color: Color(0xFF94A3B8)),
                ),
                icon: const Icon(Icons.analytics_outlined, size: 17),
                label: const Text(
                  'Evaluasi Model',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: _openModelEvaluationScreen,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHrControlCard({
    required String timeString,
    required String dateString,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [primaryNavy, secondaryNavy],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ),
                child: const Text(
                  'PANEL HR',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.surface,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                timeString,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: surfaceWhite,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            dateString,
            style: const TextStyle(fontSize: 12, color: AppColors.primarySoft),
          ),
          const SizedBox(height: 12),
          const Text(
            'Operasional SDM: kelola hitung ulang rekapitulasi bulanan, jalankan klasifikasi Gaussian Naïve Bayes (prototype-1.0), '
            'dan tinjau evaluasi model.',
            style: TextStyle(
              fontSize: 12,
              color: Color(0xFFE2E8F0),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  foregroundColor: AppColors.primary,
                ),
                icon: const Icon(Icons.calculate_outlined, size: 17),
                label: const Text(
                  'Rekap & Hitung Ulang',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                onPressed: _openAttendanceSummaryScreen,
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: surfaceWhite,
                  side: const BorderSide(color: Color(0xFF94A3B8)),
                ),
                icon: const Icon(Icons.psychology_rounded, size: 17),
                label: const Text(
                  'Klasifikasi',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: _openClassificationScreen,
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: surfaceWhite,
                  side: const BorderSide(color: Color(0xFF94A3B8)),
                ),
                icon: const Icon(Icons.analytics_outlined, size: 17),
                label: const Text(
                  'Evaluasi Model',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: _openModelEvaluationScreen,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAuthSuccessBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.successBorder),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.verified_user_outlined,
            size: 16,
            color: AppColors.success,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sesi aktif • ${widget.user.displayName} (${widget.user.roleDisplayLabel})',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.success,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGreetingCard() {
    final initialLetter = widget.user.username.isNotEmpty
        ? widget.user.username[0].toUpperCase()
        : 'K';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primarySoft,
              border: Border.all(color: AppColors.primaryBorder, width: 1.5),
            ),
            child: Center(
              child: Text(
                initialLetter,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _getGreeting(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.waving_hand_rounded,
                      size: 14,
                      color: accentGold,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  widget.user.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ID: #${widget.user.idUser} • Role: ${widget.user.role.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: textMuted),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: const Text(
              'Aktif',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF047857),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceStatusCard({
    required String timeString,
    required String dateString,
    required bool isCheckedIn,
    required bool isCheckedOut,
  }) {
    String statusText;
    if (isCheckedOut) {
      statusText =
          'Presensi Selesai (${_todayAttendance!.formattedDurasiKerja})';
    } else if (isCheckedIn) {
      statusText = 'Sudah Presensi (${_todayAttendance!.statusKehadiran})';
    } else {
      statusText = 'Belum Presensi';
    }
    final jamMasukText = isCheckedIn
        ? _todayAttendance!.formattedJamMasuk
        : '--:--';
    final jamPulangText = isCheckedOut
        ? _todayAttendance!.formattedJamPulang
        : '--:--';

    final badgeFgColor = isCheckedOut || isCheckedIn
        ? AppColors.success
        : AppColors.warning;
    final badgeBgColor = isCheckedOut || isCheckedIn
        ? AppColors.successSoft
        : AppColors.warningSoft;
    final badgeBorderColor = isCheckedOut || isCheckedIn
        ? AppColors.successBorder
        : AppColors.warningBorder;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header kartu: Tanggal & Badge Status Responsif
          SizedBox(
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calendar_today_rounded,
                            size: 14,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                dateString,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBgColor,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(color: badgeBorderColor, width: 1),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isCheckedOut
                                  ? Icons.task_alt_rounded
                                  : (isCheckedIn
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.access_time_rounded),
                              size: 13.5,
                              color: badgeFgColor,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  statusText,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: badgeFgColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    timeString,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.user.formattedOperationalHours != null
                        ? 'Jam Kerja Aktif: ${widget.user.formattedOperationalHours}'
                        : 'Jam Kerja: Sesuai Jadwal Pribadi',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                if (isCheckedOut) ...[
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successSoft,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: AppColors.successBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.timer_outlined,
                            size: 13.5,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Total Durasi Kerja: ${_todayAttendance!.formattedDurasiKerja} (${_todayAttendance!.durasiJamKerja?.toStringAsFixed(2)} Jam)',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.successDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.successSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.login_rounded,
                          color: AppColors.success,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Masuk',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                jamMasukText,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 32, width: 1, color: AppColors.border),
                const SizedBox(width: 12),
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isCheckedOut
                              ? AppColors.successSoft
                              : AppColors.warningSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isCheckedOut
                              ? Icons.check_circle_outline_rounded
                              : Icons.logout_rounded,
                          color: isCheckedOut
                              ? AppColors.success
                              : AppColors.warning,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Pulang',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                jamPulangText,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: isCheckedOut
                                      ? AppColors.successDark
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context, {
    required bool isCheckedIn,
    required bool isCheckedOut,
  }) {
    return Row(
      children: [
        // Tombol Presensi Masuk (Aktif dengan integrasi LBS & API Laravel)
        Expanded(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: isCheckedIn
                  ? () => _handlePresensiMasuk()
                  : _handlePresensiMasuk,
              borderRadius: BorderRadius.circular(14),
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 10,
                ),
                decoration: BoxDecoration(
                  color: isCheckedIn ? const Color(0xFFF0FDF4) : surfaceWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isCheckedIn
                        ? const Color(0xFF10B981)
                        : const Color(0xFF059669).withValues(alpha: 0.5),
                    width: isCheckedIn ? 2 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF059669).withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: Icon(
                        isCheckedIn
                            ? Icons.check_circle_rounded
                            : Icons.fingerprint_rounded,
                        color: const Color(0xFF059669),
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isCheckedIn ? 'Sudah Masuk' : 'Presensi Masuk',
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: primaryNavy,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isCheckedIn
                            ? 'Tercatat di Server'
                            : 'Verifikasi GPS & LBS',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          color: isCheckedIn
                              ? const Color(0xFF047857)
                              : textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Tombol Presensi Pulang (Aktif dengan integrasi LBS, API Laravel & Perhitungan Durasi)
        Expanded(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: isCheckedOut
                  ? () => _handlePresensiPulang()
                  : (isCheckedIn
                        ? _handlePresensiPulang
                        : () => _handlePresensiPulang()),
              borderRadius: BorderRadius.circular(14),
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 10,
                ),
                decoration: BoxDecoration(
                  color: isCheckedOut
                      ? AppColors.successSoft
                      : (isCheckedIn
                            ? AppColors.warningSoft
                            : AppColors.surfaceSubtle),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isCheckedOut
                        ? AppColors.success
                        : (isCheckedIn ? AppColors.warning : AppColors.border),
                    width: isCheckedOut || isCheckedIn ? 1.8 : 1,
                  ),
                  boxShadow: isCheckedOut || isCheckedIn
                      ? [
                          BoxShadow(
                            color: isCheckedOut
                                ? AppColors.success.withValues(alpha: 0.08)
                                : AppColors.warning.withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isCheckedOut
                            ? AppColors.surface
                            : (isCheckedIn
                                  ? AppColors.surface
                                  : AppColors.surface),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isCheckedOut
                              ? AppColors.successBorder
                              : (isCheckedIn
                                    ? AppColors.warningBorder
                                    : AppColors.border),
                        ),
                      ),
                      child: Icon(
                        isCheckedOut
                            ? Icons.check_circle_rounded
                            : Icons.logout_rounded,
                        color: isCheckedOut
                            ? AppColors.success
                            : (isCheckedIn
                                  ? AppColors.warning
                                  : AppColors.textSecondary),
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isCheckedOut ? 'Sudah Pulang' : 'Presensi Pulang',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isCheckedOut || isCheckedIn
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isCheckedOut
                            ? 'Selesai (${_todayAttendance!.formattedDurasiKerja})'
                            : (isCheckedIn
                                  ? 'Verifikasi GPS & LBS'
                                  : 'Menunggu Masuk'),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isCheckedOut || isCheckedIn
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: isCheckedOut
                              ? const Color(0xFF047857)
                              : (isCheckedIn
                                    ? const Color(0xFFB45309)
                                    : textMuted),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLocationInfoCard() {
    final locationName =
        _workLocation?.namaLokasi ??
        (_isLoadingInitialData
            ? 'Memuat lokasi kantor...'
            : 'Kantor Belum Terdaftar');
    final coordinatesText = _workLocation != null
        ? '${_workLocation!.latitude.toStringAsFixed(6)}, ${_workLocation!.longitude.toStringAsFixed(6)}'
        : 'Koordinat belum tersedia';
    final radiusText = _workLocation != null
        ? 'Radius ${_workLocation!.radiusMeter}m'
        : 'Radius --';

    String statusGpsText;
    Color statusGpsColor;

    if (_todayAttendance != null) {
      if (_todayAttendance!.waktuPulang != null) {
        statusGpsText =
            'Presensi pulang tervalidasi • Durasi kerja: ${_todayAttendance!.formattedDurasiKerja}';
        statusGpsColor = const Color(0xFF047857);
      } else {
        statusGpsText =
            'Presensi masuk tervalidasi (${_todayAttendance!.jarakMasukMeter?.toStringAsFixed(1) ?? "0"}m dari kantor)';
        statusGpsColor = const Color(0xFF047857);
      }
    } else if (_lastDistance != null && _lastKnownPosition != null) {
      statusGpsText =
          'Terakhir dicek: ${_lastDistance!.toStringAsFixed(1)}m '
          '(±${_lastKnownPosition!.accuracy.toStringAsFixed(1)}m • '
          '${_lastKnownPosition!.latitude.toStringAsFixed(4)}, ${_lastKnownPosition!.longitude.toStringAsFixed(4)})';
      statusGpsColor = const Color(0xFF2563EB);
    } else {
      statusGpsText = 'Siap verifikasi GPS (anti Fake GPS & cek akurasi ≤100m)';
      statusGpsColor = const Color(0xFF047857);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: primaryNavy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  color: primaryNavy,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Informasi Lokasi (LBS)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: primaryNavy,
                      ),
                    ),
                    Text(
                      'Geofence radius presensi karyawan',
                      style: TextStyle(fontSize: 11, color: textMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: Text(
                  radiusText,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: borderLight),
          const SizedBox(height: 12),
          if (_workLocations.length > 1) ...[
            DropdownButtonFormField<int>(
              initialValue: _workLocation?.idLocation,
              isExpanded: true,
              decoration: InputDecoration(
                labelText:
                    'Pilih Lokasi Kantor Aktif (${_workLocations.length} tersedia)',
                prefixIcon: const Icon(
                  Icons.business_rounded,
                  size: 18,
                  color: primaryNavy,
                ),
                filled: true,
                fillColor: backgroundLight,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: borderLight),
                ),
              ),
              items: _workLocations
                  .map(
                    (loc) => DropdownMenuItem<int>(
                      value: loc.idLocation,
                      child: Text(
                        '${loc.namaLokasi} (Radius ${loc.radiusMeter}m)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (selectedId) {
                if (selectedId == null) return;
                final picked = _workLocations.firstWhere(
                  (loc) => loc.idLocation == selectedId,
                  orElse: () => _workLocations.first,
                );
                setState(() {
                  _workLocation = picked;
                });
              },
            ),
            const SizedBox(height: 10),
          ],
          _buildInfoRow(
            icon: Icons.business_rounded,
            label: 'Titik Kantor Acuan (Database)',
            value: locationName,
          ),
          const SizedBox(height: 8),
          _buildInfoRow(
            icon: Icons.my_location_rounded,
            label: 'Koordinat Geofence Target',
            value: coordinatesText,
          ),
          const SizedBox(height: 8),
          _buildInfoRow(
            icon: Icons.sensors_rounded,
            label: 'Status Verifikasi GPS',
            value: statusGpsText,
            valueColor: statusGpsColor,
          ),
        ],
      ),
    );
  }

  Widget _buildAiModuleCard() {
    final canViewEvaluation = widget.user.isAdmin || widget.user.isHr;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentGold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.psychology_outlined,
                  color: Color(0xFFB45309),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Model Klasifikasi Naïve Bayes',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: primaryNavy,
                      ),
                    ),
                    Text(
                      'Prototipe Gaussian Naïve Bayes (5 Fitur Rekap Bulanan)',
                      style: TextStyle(fontSize: 11, color: textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: backgroundLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'Terintegrasi dengan model prototipe Gaussian Naïve Bayes berbasis 5 fitur rekapitulasi presensi bulanan '
              '(kehadiran, izin, sakit, hari kerja terverifikasi, dan persentase kehadiran). '
              'Status model masih prototipe teknis.',
              style: TextStyle(fontSize: 12, color: textDark, height: 1.45),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryNavy,
                  side: const BorderSide(color: borderLight),
                ),
                icon: const Icon(Icons.summarize_outlined, size: 17),
                label: const Text(
                  'Rekap Presensi',
                  style: TextStyle(fontSize: 12.5),
                ),
                onPressed: _openAttendanceSummaryScreen,
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: primaryNavy),
                icon: const Icon(Icons.psychology_rounded, size: 17),
                label: const Text(
                  'Hasil Klasifikasi',
                  style: TextStyle(fontSize: 12.5),
                ),
                onPressed: _openClassificationScreen,
              ),
              if (canViewEvaluation)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB45309),
                    side: const BorderSide(color: accentGold),
                  ),
                  icon: const Icon(Icons.analytics_outlined, size: 17),
                  label: const Text(
                    'Evaluasi Model',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  onPressed: _openModelEvaluationScreen,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: textMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? primaryNavy,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
