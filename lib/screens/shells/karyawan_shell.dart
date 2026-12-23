import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/user_model.dart';
import '../../services/attendance_service.dart';
import '../../services/attendance_summary_service.dart';
import '../../services/auth_service.dart';
import '../../services/classification_service.dart';
import '../../services/leave_request_service.dart';
import '../../services/location_service.dart';
import '../../services/overtime_service.dart';
import '../../services/schedule_holiday_service.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/placeholder_tab_view.dart';
import '../../widgets/profile_panel_view.dart';
import '../attendance_summary_screen.dart';
import '../auth/change_password_screen.dart';
import '../classification_screen.dart';
import '../dashboard_screen.dart';
import '../karyawan/attendance_history_screen.dart';
import '../karyawan/leave_requests_screen.dart';
import '../karyawan/my_schedule_holidays_screen.dart';
import '../karyawan/overtime_history_screen.dart';

/// Shell Navigasi Khusus Role KARYAWAN (`role == 'karyawan'`).
///
/// Bottom Navigation (4 Tab):
/// - Beranda (Presensi Masuk/Pulang GPS, validasi radius multi-lokasi, & status hari ini)
/// - Riwayat (Riwayat Presensi Harian, Rekap Bulanan, Lembur Pribadi, & Hasil Klasifikasi)
/// - Pengajuan (Pengajuan & Riwayat Izin/Sakit dengan lampiran + Jadwal Kerja & Hari Libur Pribadi)
/// - Profil (Profil lengkap + Logout resmi POST /api/logout)
class KaryawanShell extends StatefulWidget {
  final UserModel user;
  final VoidCallback onLogout;
  final VoidCallback? onRefreshProfile;
  final AttendanceService? attendanceService;
  final LocationService? locationService;
  final AttendanceSummaryService? summaryService;
  final ClassificationService? classificationService;
  final ScheduleHolidayService? scheduleHolidayService;
  final OvertimeService? overtimeService;
  final LeaveRequestService? leaveRequestService;
  final AuthService? authService;

  const KaryawanShell({
    super.key,
    required this.user,
    required this.onLogout,
    this.onRefreshProfile,
    this.attendanceService,
    this.locationService,
    this.summaryService,
    this.classificationService,
    this.scheduleHolidayService,
    this.overtimeService,
    this.leaveRequestService,
    this.authService,
  });

  @override
  State<KaryawanShell> createState() => _KaryawanShellState();
}

class _KaryawanShellState extends State<KaryawanShell> {
  int _selectedIndex = 0;

  late final AttendanceService _attendanceService;
  late final LocationService _locationService;
  late final AttendanceSummaryService _summaryService;
  late final ClassificationService _classificationService;
  late final ScheduleHolidayService _scheduleHolidayService;
  late final OvertimeService _overtimeService;
  late final LeaveRequestService _leaveRequestService;

  @override
  void initState() {
    super.initState();
    _attendanceService = widget.attendanceService ?? AttendanceService();
    _locationService = widget.locationService ?? LocationService();
    _summaryService = widget.summaryService ?? AttendanceSummaryService();
    _classificationService =
        widget.classificationService ?? ClassificationService();
    _scheduleHolidayService =
        widget.scheduleHolidayService ?? ScheduleHolidayService();
    _overtimeService = widget.overtimeService ?? OvertimeService();
    _leaveRequestService = widget.leaveRequestService ?? LeaveRequestService();
  }

  Future<void> _openLeaveRequests() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LeaveRequestsScreen(
          user: widget.user,
          leaveRequestService: _leaveRequestService,
        ),
      ),
    );
  }

  Future<void> _openChangePassword() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChangePasswordScreen(authService: widget.authService),
      ),
    );
  }

  Future<void> _openAttendanceHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AttendanceHistoryScreen(
          user: widget.user,
          attendanceService: _attendanceService,
        ),
      ),
    );
  }

  Future<void> _openOvertimeHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OvertimeHistoryScreen(
          user: widget.user,
          overtimeService: _overtimeService,
        ),
      ),
    );
  }

  Future<void> _openMyScheduleAndHolidays() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MyScheduleHolidaysScreen(
          user: widget.user,
          service: _scheduleHolidayService,
        ),
      ),
    );
  }

  void _openPersonalSummaries() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AttendanceSummaryScreen(
          user: widget.user,
          summaryService: _summaryService,
          classificationService: _classificationService,
          attendanceService: _attendanceService,
        ),
      ),
    );
  }

  void _openPersonalClassifications() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClassificationScreen(
          user: widget.user,
          classificationService: _classificationService,
          summaryService: _summaryService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      'Beranda Karyawan',
      'Riwayat & Rekap',
      'Pengajuan & Jadwal',
      'Profil Karyawan',
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      // Beranda sudah menggunakan AppBar sendiri dari DashboardScreen agar aksi refresh & GPS tetap utuh
      appBar: _selectedIndex == 0
          ? null
          : buildEnterpriseAppBar(
              title: titles[_selectedIndex],
              subtitle: 'PT Prima Rama Jaya • Karyawan',
            ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          DashboardScreen(
            user: widget.user,
            onLogout: widget.onLogout,
            attendanceService: _attendanceService,
            locationService: _locationService,
            attendanceSummaryService: _summaryService,
            classificationService: _classificationService,
            embeddedInShell: true,
          ),
          _buildRiwayatTab(),
          _buildPengajuanTab(),
          ProfilePanelView(
            user: widget.user,
            onLogout: widget.onLogout,
            onRefreshProfile: widget.onRefreshProfile,
            onChangePassword: _openChangePassword,
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) =>
              setState(() => _selectedIndex = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard_rounded),
              label: 'Beranda',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(Icons.history_rounded),
              label: 'Riwayat',
            ),
            NavigationDestination(
              icon: Icon(Icons.edit_calendar_outlined),
              selectedIcon: Icon(Icons.edit_calendar_rounded),
              label: 'Pengajuan',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Profil',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRiwayatTab() {
    return PlaceholderTabView(
      headerIcon: Icons.history_rounded,
      title: 'Riwayat & Rekapitulasi Pribadi',
      description: 'Pantau riwayat presensi harian, catatan lembur, rekapitulasi bulanan 5 fitur, serta hasil klasifikasi kedisiplinan pribadi Anda.',
      items: [
        PlaceholderModuleItem(
          icon: Icons.calendar_view_day_outlined,
          title: 'Riwayat Presensi Harian',
          subtitle: 'Daftar lengkap check-in & check-out per tanggal dengan filter bulan',
          onTap: _openAttendanceHistory,
        ),
        PlaceholderModuleItem(
          icon: Icons.more_time_rounded,
          title: 'Catatan Lembur Pribadi',
          subtitle:
              'Riwayat durasi lembur & status verifikasi dari HR (read-only)',
          onTap: _openOvertimeHistory,
        ),
        PlaceholderModuleItem(
          icon: Icons.summarize_outlined,
          title: 'Rekapitulasi Presensi Bulanan',
          subtitle: 'Lihat presensi hari ini & rekap bulanan 5 fitur Anda',
          onTap: _openPersonalSummaries,
        ),
        PlaceholderModuleItem(
          icon: Icons.psychology_outlined,
          title: 'Hasil Klasifikasi Kedisiplinan',
          subtitle: 'Lihat hasil klasifikasi Gaussian Naïve Bayes pribadi (read-only)',
          onTap: _openPersonalClassifications,
        ),
      ],
    );
  }

  Widget _buildPengajuanTab() {
    return PlaceholderTabView(
      headerIcon: Icons.edit_calendar_rounded,
      title: 'Pengajuan Izin/Sakit & Jadwal Kerja',
      description: 'Ajukan izin atau sakit beserta lampiran pendukung ke HR, pantau status verifikasi, serta periksa jadwal kerja dan kalender hari libur Anda.',
      items: [
        PlaceholderModuleItem(
          icon: Icons.medical_services_outlined,
          title: 'Ajukan Izin / Sakit',
          subtitle: 'Kirim pengajuan beserta lampiran bukti PDF/JPG/PNG & pantau status verifikasi HR',
          onTap: _openLeaveRequests,
        ),
        PlaceholderModuleItem(
          icon: Icons.schedule_rounded,
          title: 'Jadwal Kerja & Hari Libur Pribadi',
          subtitle: 'Lihat jam kerja aktif, hari libur mingguan, OFF khusus, & kalender libur',
          onTap: _openMyScheduleAndHolidays,
        ),
      ],
    );
  }
}
