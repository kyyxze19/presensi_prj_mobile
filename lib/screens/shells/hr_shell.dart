import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/user_model.dart';
import '../../services/attendance_service.dart';
import '../../services/attendance_summary_service.dart';
import '../../services/auth_service.dart';
import '../../services/classification_service.dart';
import '../../services/hr_directory_service.dart';
import '../../services/leave_request_service.dart';
import '../../services/overtime_service.dart';
import '../../services/report_service.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/placeholder_tab_view.dart';
import '../../widgets/profile_panel_view.dart';
import '../attendance_summary_screen.dart';
import '../auth/change_password_screen.dart';
import '../classification_screen.dart';
import '../hr/hr_attendance_monitoring_screen.dart';
import '../hr/hr_attendance_report_screen.dart';
import '../hr/hr_classification_report_screen.dart';
import '../hr/hr_leave_verification_screen.dart';
import '../hr/hr_overtime_approval_screen.dart';
import '../model_evaluation_screen.dart';

/// Shell Navigasi Khusus Role HR (`role == 'hr'`).
///
/// Bottom Navigation (4 Tab):
/// - Beranda
/// - Verifikasi (Monitoring Presensi, Verifikasi Izin/Sakit, & Persetujuan Lembur — Tahap 6D.1–6D.3)
/// - Naïve Bayes (Akses penuh HR: AttendanceSummaryScreen + recalculate, ClassificationScreen + classify, ModelEvaluationScreen)
/// - Laporan (Laporan Presensi Bulanan, Laporan Klasifikasi, & Ekspor CSV/PDF — Tahap 6D.4)
///
/// ATURAN RBAC:
/// - HR TIDAK memiliki tombol Presensi Masuk/Pulang.
/// - HR adalah satu-satunya role yang memiliki tombol Recalculate, Classify, & Ekspor Laporan.
/// - HR dapat mengakses Evaluasi Model (`GET /classifications/evaluation`).
class HrShell extends StatefulWidget {
  final UserModel user;
  final VoidCallback onLogout;
  final VoidCallback? onRefreshProfile;
  final AttendanceService? attendanceService;
  final AttendanceSummaryService? summaryService;
  final ClassificationService? classificationService;
  final HrDirectoryService? directoryService;
  final LeaveRequestService? leaveRequestService;
  final OvertimeService? overtimeService;
  final ReportService? reportService;
  final ReportFileSaver? reportFileSaver;
  final AuthService? authService;

  const HrShell({
    super.key,
    required this.user,
    required this.onLogout,
    this.onRefreshProfile,
    this.attendanceService,
    this.summaryService,
    this.classificationService,
    this.directoryService,
    this.leaveRequestService,
    this.overtimeService,
    this.reportService,
    this.reportFileSaver,
    this.authService,
  });

  @override
  State<HrShell> createState() => _HrShellState();
}

class _HrShellState extends State<HrShell> {
  int _selectedIndex = 0;
  late DateTime _now;
  Timer? _clockTimer;

  late final AttendanceService _attendanceService;
  late final AttendanceSummaryService _summaryService;
  late final ClassificationService _classificationService;
  late final HrDirectoryService _directoryService;
  late final LeaveRequestService _leaveRequestService;
  late final OvertimeService _overtimeService;
  late final ReportService _reportService;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _attendanceService = widget.attendanceService ?? AttendanceService();
    _summaryService = widget.summaryService ?? AttendanceSummaryService();
    _classificationService =
        widget.classificationService ?? ClassificationService();
    _directoryService = widget.directoryService ?? HrDirectoryService();
    _leaveRequestService = widget.leaveRequestService ?? LeaveRequestService();
    _overtimeService = widget.overtimeService ?? OvertimeService();
    _reportService = widget.reportService ?? ReportService();

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  void _openAttendanceMonitoring() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HrAttendanceMonitoringScreen(
          user: widget.user,
          attendanceService: _attendanceService,
          directoryService: _directoryService,
        ),
      ),
    );
  }

  void _openLeaveVerification() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HrLeaveVerificationScreen(
          user: widget.user,
          leaveRequestService: _leaveRequestService,
        ),
      ),
    );
  }

  void _openOvertimeApproval() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HrOvertimeApprovalScreen(
          user: widget.user,
          overtimeService: _overtimeService,
          directoryService: _directoryService,
        ),
      ),
    );
  }

  void _openAttendanceSummaries() {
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

  void _openClassifications() {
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

  void _openAttendanceReport() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HrAttendanceReportScreen(
          user: widget.user,
          reportService: _reportService,
          directoryService: _directoryService,
          fileSaver: widget.reportFileSaver,
        ),
      ),
    );
  }

  void _openClassificationReport() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HrClassificationReportScreen(
          user: widget.user,
          reportService: _reportService,
          directoryService: _directoryService,
          fileSaver: widget.reportFileSaver,
        ),
      ),
    );
  }

  void _openProfileModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.72,
        child: ProfilePanelView(
          user: widget.user,
          onLogout: () {
            Navigator.of(ctx).pop();
            widget.onLogout();
          },
          onRefreshProfile: widget.onRefreshProfile,
          onChangePassword: () {
            Navigator.of(ctx).pop();
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    ChangePasswordScreen(authService: widget.authService),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      'Beranda HR',
      'Verifikasi Operasional',
      'Klasifikasi Naïve Bayes',
      'Laporan HR',
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: buildEnterpriseAppBar(
        title: titles[_selectedIndex],
        subtitle: 'PT Prima Rama Jaya • Human Resources',
        actions: [
          IconButton(
            tooltip: 'Profil & Logout',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: _openProfileModal,
          ),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            _buildHomeTab(),
            _buildVerifikasiTab(),
            _buildNaiveBayesTab(),
            _buildLaporanTab(),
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
              icon: Icon(Icons.fact_check_outlined),
              selectedIcon: Icon(Icons.fact_check_rounded),
              label: 'Verifikasi',
            ),
            NavigationDestination(
              icon: Icon(Icons.psychology_outlined),
              selectedIcon: Icon(Icons.psychology_rounded),
              label: 'Naïve Bayes',
            ),
            NavigationDestination(
              icon: Icon(Icons.description_outlined),
              selectedIcon: Icon(Icons.description_rounded),
              label: 'Laporan',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeTab() {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        EnterpriseCard(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    const EnterprisePillBadge(
                      label: 'PANEL HUMAN RESOURCES (HR)',
                      icon: Icons.groups_outlined,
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
                'Kelola operasional kehadiran karyawan, hitung ulang rekapitulasi bulanan, '
                'eksekusi klasifikasi Gaussian Naïve Bayes (prototype-1.0), serta tinjau evaluasi model.',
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
        const Row(
          children: [
            Expanded(
              child: EnterpriseStatCard(
                icon: Icons.fact_check_outlined,
                label: 'Modul Verifikasi',
                value: '3 Modul',
                helper: 'Presensi, Izin/Sakit, Lembur',
                accentColor: AppColors.primary,
                softBackground: AppColors.primarySoft,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: EnterpriseStatCard(
                icon: Icons.psychology_outlined,
                label: 'Model Aktif',
                value: 'prototype-1.0',
                helper: 'Gaussian Naïve Bayes',
                accentColor: AppColors.info,
                softBackground: AppColors.infoSoft,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        EnterpriseCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Aksi Operasional Naïve Bayes & Rekap (Aktif)',
                style: AppTypography.cardTitle,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.calculate_outlined, size: 17),
                  label: const Text('Rekap & Hitung Ulang'),
                  onPressed: _openAttendanceSummaries,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryDark,
                  ),
                  icon: const Icon(Icons.psychology_rounded, size: 17),
                  label: const Text('Klasifikasi Naïve Bayes'),
                  onPressed: _openClassifications,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.analytics_outlined, size: 17),
                  label: const Text('Evaluasi Model'),
                  onPressed: _openEvaluation,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVerifikasiTab() {
    return PlaceholderTabView(
      headerIcon: Icons.fact_check_rounded,
      title: 'Verifikasi & Monitoring Operasional HR',
      description: 'Pantau presensi harian, verifikasi pengajuan izin/sakit, serta setujui atau tolak catatan lembur seluruh karyawan.',
      items: [
        PlaceholderModuleItem(
          icon: Icons.assignment_ind_outlined,
          title: 'Monitoring Presensi Harian',
          subtitle: 'Pantau presensi seluruh karyawan berdasarkan tanggal, departemen, karyawan, & status',
          onTap: _openAttendanceMonitoring,
        ),
        PlaceholderModuleItem(
          icon: Icons.medical_information_outlined,
          title: 'Verifikasi Izin & Sakit',
          subtitle: 'Setujui atau tolak pengajuan izin/sakit karyawan beserta lampiran bukti',
          onTap: _openLeaveVerification,
        ),
        PlaceholderModuleItem(
          icon: Icons.more_time_rounded,
          title: 'Persetujuan Lembur',
          subtitle:
              'Tinjau, validasi durasi, dan setujui/tolak lembur karyawan',
          onTap: _openOvertimeApproval,
        ),
      ],
    );
  }

  Widget _buildNaiveBayesTab() {
    return PlaceholderTabView(
      headerIcon: Icons.psychology_rounded,
      title: 'Modul Rekapitulasi & Gaussian Naïve Bayes',
      description: 'Seluruh alur rekapitulasi bulanan, eksekusi klasifikasi (prototype-1.0), dan evaluasi model aktif untuk role HR.',
      items: [
        PlaceholderModuleItem(
          icon: Icons.calculate_outlined,
          title: 'Rekapitulasi Presensi & Hitung Ulang',
          subtitle: 'Lihat 5 fitur rekap bulanan dan hitung ulang rekapitulasi kehadiran karyawan',
          onTap: _openAttendanceSummaries,
        ),
        PlaceholderModuleItem(
          icon: Icons.psychology_rounded,
          title: 'Hasil & Eksekusi Klasifikasi',
          subtitle: 'Jalankan klasifikasi kedisiplinan berdasarkan periode, karyawan, atau rekap tertentu',
          onTap: _openClassifications,
        ),
        PlaceholderModuleItem(
          icon: Icons.analytics_outlined,
          title: 'Evaluasi Model Prototipe',
          subtitle: 'Tinjau informasi model, distribusi data latih, catatan metodologis, & peringatan',
          onTap: _openEvaluation,
        ),
      ],
    );
  }

  Widget _buildLaporanTab() {
    return PlaceholderTabView(
      headerIcon: Icons.description_rounded,
      title: 'Laporan & Ekspor (CSV / PDF)',
      description: 'Akses laporan presensi bulanan dan laporan klasifikasi Gaussian Naïve Bayes (prototype-1.0) beserta ekspor CSV dan PDF khusus HR.',
      items: [
        PlaceholderModuleItem(
          icon: Icons.table_chart_outlined,
          title: 'Laporan Presensi Bulanan',
          subtitle:
              'Ringkasan bulanan, filter departemen/karyawan, & ekspor CSV/PDF',
          onTap: _openAttendanceReport,
        ),
        PlaceholderModuleItem(
          icon: Icons.pie_chart_outline_rounded,
          title: 'Laporan Klasifikasi Kedisiplinan',
          subtitle: 'Distribusi kelas Disiplin/Cukup/Tidak Disiplin, disclaimer prototipe, & ekspor CSV/PDF',
          onTap: _openClassificationReport,
        ),
      ],
    );
  }
}
