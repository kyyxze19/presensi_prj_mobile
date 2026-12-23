import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/user_model.dart';
import '../../models/work_location_model.dart';
import '../../services/admin/admin_activity_log_service.dart';
import '../../services/admin/admin_calendar_service.dart';
import '../../services/admin/admin_employee_service.dart';
import '../../services/admin/admin_organization_service.dart';
import '../../services/admin/admin_schedule_service.dart';
import '../../services/admin/admin_user_service.dart';
import '../../services/admin/admin_work_location_service.dart';
import '../../services/attendance_service.dart';
import '../../services/attendance_summary_service.dart';
import '../../services/auth_service.dart';
import '../../services/classification_service.dart';
import '../../services/hr_directory_service.dart';
import '../../services/location_service.dart';
import '../../services/report_service.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/placeholder_tab_view.dart';
import '../../widgets/profile_panel_view.dart';
import '../admin/admin_activity_logs_screen.dart';
import '../admin/admin_departments_screen.dart';
import '../admin/admin_employee_day_offs_screen.dart';
import '../admin/admin_employee_work_schedules_screen.dart';
import '../admin/admin_employees_screen.dart';
import '../admin/admin_holidays_screen.dart';
import '../admin/admin_positions_screen.dart';
import '../admin/admin_users_screen.dart';
import '../admin/admin_work_locations_screen.dart';
import '../admin/admin_work_schedules_screen.dart';
import '../attendance_summary_screen.dart';
import '../auth/change_password_screen.dart';
import '../classification_screen.dart';
import '../hr/hr_attendance_report_screen.dart';
import '../hr/hr_classification_report_screen.dart';
import '../model_evaluation_screen.dart';

/// Shell Navigasi Khusus Role ADMIN (`role == 'admin'`).
///
/// Bottom Navigation (5 Tab — Final Tahap 6E.8):
/// - Beranda (Ringkasan & Akses Cepat Monitoring)
/// - Master (Master Data: Departemen, Jabatan, Karyawan, Pengguna, Lokasi Kerja)
/// - Operasional (Jadwal Kerja, Penempatan Jadwal, Hari Libur, Override Karyawan)
/// - Monitoring (Read-only Rekap, Klasifikasi, Evaluasi Model, Laporan, & Activity Logs)
/// - Profil
///
/// ATURAN RBAC:
/// - Admin TIDAK memiliki tombol Presensi Masuk/Pulang.
/// - Admin TIDAK memiliki tombol Recalculate maupun Classify (khusus HR).
/// - Admin memiliki akses penuh Master Data & Operasional, serta Monitoring Read-Only & Activity Logs.
class AdminShell extends StatefulWidget {
  final UserModel user;
  final VoidCallback onLogout;
  final VoidCallback? onRefreshProfile;
  final AttendanceService? attendanceService;
  final AttendanceSummaryService? summaryService;
  final ClassificationService? classificationService;
  final ReportService? reportService;
  final HrDirectoryService? directoryService;
  final AdminOrganizationService? organizationService;
  final AdminEmployeeService? employeeService;
  final AdminUserService? userService;
  final AdminWorkLocationService? workLocationService;
  final AdminScheduleService? scheduleService;
  final AdminCalendarService? calendarService;
  final AdminActivityLogService? activityLogService;
  final LocationService? locationService;
  final AuthService? authService;

  const AdminShell({
    super.key,
    required this.user,
    required this.onLogout,
    this.onRefreshProfile,
    this.attendanceService,
    this.summaryService,
    this.classificationService,
    this.reportService,
    this.directoryService,
    this.organizationService,
    this.employeeService,
    this.userService,
    this.workLocationService,
    this.scheduleService,
    this.calendarService,
    this.activityLogService,
    this.locationService,
    this.authService,
  });

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _selectedIndex = 0;
  late DateTime _now;
  Timer? _clockTimer;

  late final AttendanceService _attendanceService;
  late final AttendanceSummaryService _summaryService;
  late final ClassificationService _classificationService;
  late final ReportService _reportService;
  late final HrDirectoryService _directoryService;
  late final AdminOrganizationService _organizationService;
  late final AdminEmployeeService _employeeService;
  late final AdminUserService _userService;
  late final AdminWorkLocationService _workLocationService;
  late final AdminScheduleService _scheduleService;
  late final AdminCalendarService _calendarService;
  late final AdminActivityLogService _activityLogService;

  WorkLocationModel? _officeLocation;
  bool _isLoadingLocation = true;
  String? _locationError;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _attendanceService = widget.attendanceService ?? AttendanceService();
    _summaryService = widget.summaryService ?? AttendanceSummaryService();
    _classificationService =
        widget.classificationService ?? ClassificationService();
    _reportService = widget.reportService ?? ReportService();
    _directoryService = widget.directoryService ?? HrDirectoryService();
    _organizationService =
        widget.organizationService ?? AdminOrganizationService();
    _employeeService = widget.employeeService ?? AdminEmployeeService();
    _userService = widget.userService ?? AdminUserService();
    _workLocationService =
        widget.workLocationService ?? AdminWorkLocationService();
    _scheduleService = widget.scheduleService ?? AdminScheduleService();
    _calendarService = widget.calendarService ?? AdminCalendarService();
    _activityLogService =
        widget.activityLogService ?? AdminActivityLogService();

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });

    _loadOfficeLocation();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadOfficeLocation() async {
    setState(() {
      _isLoadingLocation = true;
      _locationError = null;
    });

    final location = await _attendanceService.fetchActiveWorkLocation();
    if (!mounted) return;

    setState(() {
      _isLoadingLocation = false;
      _officeLocation = location;
      _locationError = _attendanceService.lastLocationError;
    });
  }

  void _openReadOnlySummaries() {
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

  void _openReadOnlyClassifications() {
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

  void _openEvaluation() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ModelEvaluationScreen(
          user: widget.user,
          classificationService: _classificationService,
        ),
      ),
    );
  }

  void _openReadOnlyAttendanceReport() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HrAttendanceReportScreen(
          user: widget.user,
          reportService: _reportService,
          directoryService: _directoryService,
        ),
      ),
    );
  }

  void _openReadOnlyClassificationReport() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HrClassificationReportScreen(
          user: widget.user,
          reportService: _reportService,
          directoryService: _directoryService,
        ),
      ),
    );
  }

  void _openDepartments() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminDepartmentsScreen(
          user: widget.user,
          service: _organizationService,
        ),
      ),
    );
  }

  void _openPositions() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminPositionsScreen(
          user: widget.user,
          service: _organizationService,
        ),
      ),
    );
  }

  void _openEmployees() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminEmployeesScreen(
          user: widget.user,
          employeeService: _employeeService,
          organizationService: _organizationService,
        ),
      ),
    );
  }

  void _openUsers() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminUsersScreen(
          user: widget.user,
          userService: _userService,
          employeeService: _employeeService,
        ),
      ),
    );
  }

  Future<void> _openWorkLocations() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminWorkLocationsScreen(
          user: widget.user,
          service: _workLocationService,
          locationService: widget.locationService,
        ),
      ),
    );
    if (mounted) {
      _loadOfficeLocation();
    }
  }

  void _openWorkSchedules() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminWorkSchedulesScreen(
          user: widget.user,
          service: _scheduleService,
        ),
      ),
    );
  }

  void _openEmployeeWorkSchedules() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminEmployeeWorkSchedulesScreen(
          user: widget.user,
          scheduleService: _scheduleService,
          employeeService: _employeeService,
        ),
      ),
    );
  }

  void _openHolidays() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminHolidaysScreen(
          user: widget.user,
          calendarService: _calendarService,
          organizationService: _organizationService,
        ),
      ),
    );
  }

  void _openEmployeeDayOffs() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminEmployeeDayOffsScreen(
          user: widget.user,
          calendarService: _calendarService,
          employeeService: _employeeService,
        ),
      ),
    );
  }

  void _openActivityLogs() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminActivityLogsScreen(
          user: widget.user,
          activityLogService: _activityLogService,
          userService: _userService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      'Beranda Admin',
      'Master Data',
      'Operasional',
      'Monitoring',
      'Profil Admin',
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: buildEnterpriseAppBar(
        title: titles[_selectedIndex],
        subtitle: 'PT Prima Rama Jaya • Administrator',
        actions: [
          if (_selectedIndex == 0)
            IconButton(
              tooltip: 'Segarkan',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loadOfficeLocation,
            ),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            _buildHomeTab(),
            _buildMasterTab(),
            _buildOperationalTab(),
            _buildMonitoringTab(),
            ProfilePanelView(
              user: widget.user,
              onLogout: widget.onLogout,
              onRefreshProfile: widget.onRefreshProfile,
              onChangePassword: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        ChangePasswordScreen(authService: widget.authService),
                  ),
                );
              },
            ),
          ],
        ),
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
              icon: Icon(Icons.admin_panel_settings_outlined),
              selectedIcon: Icon(Icons.admin_panel_settings_rounded),
              label: 'Master',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month_rounded),
              label: 'Operasional',
            ),
            NavigationDestination(
              icon: Icon(Icons.monitor_heart_outlined),
              selectedIcon: Icon(Icons.monitor_heart_rounded),
              label: 'Monitoring',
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

  Widget _buildHomeTab() {
    return RefreshIndicator(
      onRefresh: _loadOfficeLocation,
      color: AppColors.primary,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          // Clean Enterprise Admin Greeting Header (no heavy gradient)
          EnterpriseCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    const EnterprisePillBadge(
                      label: 'PANEL ADMINISTRATOR',
                      icon: Icons.verified_user_outlined,
                    ),
                    EnterprisePillBadge(
                      label: AppFormatters.formatClockWib(_now),
                      foregroundColor: AppColors.textPrimary,
                      backgroundColor: AppColors.surfaceSubtle,
                      borderColor: AppColors.border,
                      icon: Icons.schedule_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '${AppFormatters.formatGreeting(_now)}, ${widget.user.displayName}',
                  style: AppTypography.pageTitle,
                ),
                const SizedBox(height: 4),
                Text(
                  AppFormatters.formatIndonesianDate(_now),
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Kewenangan Admin: konfigurasi sistem, manajemen master data, audit aktivitas, '
                  'serta monitoring read-only presensi & evaluasi model. '
                  'Operasional hitung ulang rekap & eksekusi klasifikasi dikelola oleh role HR.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_locationError != null) ...[
            EnterpriseInfoBanner.danger(
              message: _locationError!,
              trailing: TextButton(
                onPressed: _loadOfficeLocation,
                child: const Text('Coba Lagi'),
              ),
            ),
            const SizedBox(height: 14),
          ],
          // Ringkasan Statistik Operasional Sistem
          Row(
            children: [
              Expanded(
                child: EnterpriseStatCard(
                  icon: Icons.verified_user_outlined,
                  label: 'Hak Akses',
                  value: 'Admin',
                  helper: 'Master & Monitoring',
                  accentColor: AppColors.primary,
                  softBackground: AppColors.primarySoft,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: EnterpriseStatCard(
                  icon: Icons.grid_view_rounded,
                  label: 'Modul Admin',
                  value: '10 Aktif',
                  helper: 'Master & Audit',
                  accentColor: AppColors.success,
                  softBackground: AppColors.successSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          EnterpriseCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      color: AppColors.primary,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Lokasi Geofence Kantor Aktif',
                        style: AppTypography.cardTitle,
                      ),
                    ),
                    if (!_isLoadingLocation && _officeLocation != null)
                      EnterprisePillBadge(
                        label: 'Radius ${_officeLocation!.radiusMeter} m',
                        foregroundColor: AppColors.primary,
                        backgroundColor: AppColors.primarySoft,
                        borderColor: AppColors.primaryBorder,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_isLoadingLocation)
                  const LinearProgressIndicator()
                else if (_officeLocation != null) ...[
                  Text(
                    _officeLocation!.namaLokasi,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Koordinat: ${_officeLocation!.latitude.toStringAsFixed(6)}, '
                    '${_officeLocation!.longitude.toStringAsFixed(6)}',
                    style: AppTypography.caption,
                  ),
                ] else
                  const Text(
                    'Belum ada lokasi kerja aktif.',
                    style: AppTypography.caption,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          EnterpriseCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Akses Cepat Monitoring (Read-Only)',
                  style: AppTypography.cardTitle,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.summarize_outlined, size: 17),
                        label: const Text(
                          'Rekap Presensi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: _openReadOnlySummaries,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.psychology_outlined, size: 17),
                        label: const Text(
                          'Hasil Klasifikasi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: _openReadOnlyClassifications,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.analytics_outlined, size: 17),
                        label: const Text(
                          'Evaluasi Model',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: _openEvaluation,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.history_rounded, size: 17),
                        label: const Text(
                          'Activity Logs',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: _openActivityLogs,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMasterTab() {
    return PlaceholderTabView(
      headerIcon: Icons.admin_panel_settings_rounded,
      title: 'Master Data Sistem (Khusus Admin)',
      description: 'Kelola master data Departemen, Jabatan, Karyawan, Pengguna, & Lokasi Kerja.',
      items: [
        PlaceholderModuleItem(
          icon: Icons.apartment_outlined,
          title: 'Departemen',
          subtitle:
              'CRUD departemen / unit kerja, jumlah karyawan, & status aktif',
          onTap: _openDepartments,
        ),
        PlaceholderModuleItem(
          icon: Icons.work_outline_rounded,
          title: 'Jabatan',
          subtitle:
              'CRUD jabatan, level jabatan, jumlah karyawan, & status aktif',
          onTap: _openPositions,
        ),
        PlaceholderModuleItem(
          icon: Icons.badge_outlined,
          title: 'Data Karyawan',
          subtitle: 'CRUD karyawan, kode karyawan, departemen, jabatan, & nonaktifkan',
          onTap: _openEmployees,
        ),
        PlaceholderModuleItem(
          icon: Icons.manage_accounts_outlined,
          title: 'Akun Pengguna & Role',
          subtitle: 'CRUD user, penetapan role (admin/hr/karyawan), reset password, & status aktif',
          onTap: _openUsers,
        ),
        PlaceholderModuleItem(
          icon: Icons.add_location_alt_outlined,
          title: 'Lokasi Kerja',
          subtitle: 'Pengaturan koordinat latitude/longitude, radius geofence, & status lokasi',
          onTap: _openWorkLocations,
        ),
      ],
    );
  }

  Widget _buildOperationalTab() {
    return PlaceholderTabView(
      headerIcon: Icons.calendar_month_rounded,
      title: 'Konfigurasi Operasional (Khusus Admin)',
      description: 'Kelola Jadwal Kerja, Penempatan Jadwal Karyawan, Hari Libur, & Override Karyawan.',
      items: [
        PlaceholderModuleItem(
          icon: Icons.schedule_rounded,
          title: 'Jadwal Kerja',
          subtitle: 'CRUD jadwal reguler/shift, jam masuk/pulang, toleransi, & hari kerja',
          onTap: _openWorkSchedules,
        ),
        PlaceholderModuleItem(
          icon: Icons.event_available_outlined,
          title: 'Penempatan Jadwal Karyawan',
          subtitle:
              'Penugasan jadwal kerja per karyawan & rentang tanggal berlaku',
          onTap: _openEmployeeWorkSchedules,
        ),
        PlaceholderModuleItem(
          icon: Icons.celebration_outlined,
          title: 'Hari Libur',
          subtitle: 'Kalender hari libur nasional, cuti bersama, & perusahaan per cakupan',
          onTap: _openHolidays,
        ),
        PlaceholderModuleItem(
          icon: Icons.event_busy_outlined,
          title: 'Hari Libur / Override Karyawan',
          subtitle: 'Jadwal OFF / kerja khusus per karyawan & tanggal tertentu',
          onTap: _openEmployeeDayOffs,
        ),
      ],
    );
  }

  Widget _buildMonitoringTab() {
    return PlaceholderTabView(
      headerIcon: Icons.monitor_heart_rounded,
      title: 'Monitoring & Audit (Read-Only)',
      description: 'Admin memantau rekapitulasi, hasil klasifikasi, evaluasi model prototipe, dan log aktivitas sistem tanpa mengubah aksi operasional HR.',
      items: [
        PlaceholderModuleItem(
          icon: Icons.summarize_outlined,
          title: 'Rekapitulasi Presensi (Read-Only)',
          subtitle: 'Lihat 5 fitur rekap bulanan seluruh karyawan',
          onTap: _openReadOnlySummaries,
        ),
        PlaceholderModuleItem(
          icon: Icons.psychology_outlined,
          title: 'Hasil Klasifikasi Naïve Bayes (Read-Only)',
          subtitle: 'Lihat kelas prediksi, model_version, & skor log-posterior',
          onTap: _openReadOnlyClassifications,
        ),
        PlaceholderModuleItem(
          icon: Icons.analytics_outlined,
          title: 'Evaluasi Model Prototipe',
          subtitle: 'Status prototipe, metadata model_info, distribusi latih, & audit_data',
          onTap: _openEvaluation,
        ),
        PlaceholderModuleItem(
          icon: Icons.table_chart_outlined,
          title: 'Laporan Presensi (Read-Only)',
          subtitle: 'Pantau laporan presensi bulanan tanpa akses ekspor HR',
          onTap: _openReadOnlyAttendanceReport,
        ),
        PlaceholderModuleItem(
          icon: Icons.pie_chart_outline_rounded,
          title: 'Laporan Klasifikasi (Read-Only)',
          subtitle:
              'Pantau distribusi laporan klasifikasi tanpa akses ekspor HR',
          onTap: _openReadOnlyClassificationReport,
        ),
        PlaceholderModuleItem(
          icon: Icons.history_rounded,
          title: 'Activity Logs (Audit Trail)',
          subtitle: 'Pantau seluruh jejak aktivitas autentikasi & mutasi data sistem (Read-Only)',
          onTap: _openActivityLogs,
        ),
      ],
    );
  }
}
