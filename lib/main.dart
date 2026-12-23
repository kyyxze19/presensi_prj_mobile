import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'models/user_model.dart';
import 'screens/auth/access_denied_screen.dart';
import 'screens/auth/offline_session_screen.dart';
import 'screens/login_screen.dart';
import 'screens/shells/admin_shell.dart';
import 'screens/shells/hr_shell.dart';
import 'screens/shells/karyawan_shell.dart';
import 'services/admin/admin_activity_log_service.dart';
import 'services/admin/admin_calendar_service.dart';
import 'services/admin/admin_employee_service.dart';
import 'services/admin/admin_organization_service.dart';
import 'services/admin/admin_schedule_service.dart';
import 'services/admin/admin_user_service.dart';
import 'services/admin/admin_work_location_service.dart';
import 'services/attendance_service.dart';
import 'services/attendance_summary_service.dart';
import 'services/auth_service.dart';
import 'services/classification_service.dart';
import 'services/hr_directory_service.dart';
import 'services/leave_request_service.dart';
import 'services/location_service.dart';
import 'services/overtime_service.dart';
import 'services/report_service.dart';
import 'services/schedule_holiday_service.dart';
import 'services/token_storage_service.dart';
import 'state/auth_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PresensiApp());
}

/// Root widget aplikasi Sistem Presensi Karyawan PT Prima Rama Jaya
class PresensiApp extends StatelessWidget {
  final AuthController? authController;

  const PresensiApp({super.key, this.authController});

  // Alias warna dipertahankan untuk kompatibilitas referensi lama
  static const Color primaryNavy = AppTheme.primaryNavy;
  static const Color secondaryNavy = AppTheme.secondaryNavy;
  static const Color accentGold = AppTheme.accentGold;
  static const Color goldLight = AppTheme.goldLight;
  static const Color backgroundLight = AppTheme.backgroundLight;
  static const Color surfaceWhite = AppTheme.surfaceWhite;
  static const Color borderLight = AppTheme.borderLight;
  static const Color textDark = AppTheme.textDark;
  static const Color textMuted = AppTheme.textMuted;

  @override
  Widget build(BuildContext context) {
    final controller = authController ?? AuthController();

    return ChangeNotifierProvider<AuthController>.value(
      value: controller,
      child: MaterialApp(
        title: 'Sistem Presensi Karyawan',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const AuthGate(),
      ),
    );
  }
}

/// Gerbang Autentikasi & Routing RBAC 3 Role (AuthGate)
///
/// Menentukan tampilan berdasarkan `AuthController`:
/// - `checking` → Splash loading
/// - `offlineWithToken` → `OfflineSessionScreen` (token tetap dipertahankan!)
/// - `unauthenticated` → `LoginScreen`
/// - `authenticated` → routing role eksplisit:
///   - `AppRole.admin` → `AdminShell`
///   - `AppRole.hr` → `HrShell`
///   - `AppRole.karyawan` → `KaryawanShell`
///   - `AppRole.unknown` → `AccessDeniedScreen` (TIDAK pernah fallback ke Karyawan!)
class AuthGate extends StatefulWidget {
  final AuthService? authService;
  final TokenStorageService? tokenStorage;
  final AuthController? authController;
  final AttendanceService? attendanceService;
  final LocationService? locationService;
  final AttendanceSummaryService? summaryService;
  final ClassificationService? classificationService;
  final ScheduleHolidayService? scheduleHolidayService;
  final OvertimeService? overtimeService;
  final LeaveRequestService? leaveRequestService;
  final HrDirectoryService? hrDirectoryService;
  final ReportService? reportService;
  final AdminOrganizationService? adminOrganizationService;
  final AdminEmployeeService? adminEmployeeService;
  final AdminUserService? adminUserService;
  final AdminWorkLocationService? adminWorkLocationService;
  final AdminScheduleService? adminScheduleService;
  final AdminCalendarService? adminCalendarService;
  final AdminActivityLogService? adminActivityLogService;

  const AuthGate({
    super.key,
    this.authService,
    this.tokenStorage,
    this.authController,
    this.attendanceService,
    this.locationService,
    this.summaryService,
    this.classificationService,
    this.scheduleHolidayService,
    this.overtimeService,
    this.leaveRequestService,
    this.hrDirectoryService,
    this.reportService,
    this.adminOrganizationService,
    this.adminEmployeeService,
    this.adminUserService,
    this.adminWorkLocationService,
    this.adminScheduleService,
    this.adminCalendarService,
    this.adminActivityLogService,
  });

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  AuthController? _localController;
  late AuthController _controller;

  @override
  void initState() {
    super.initState();
    final providerController = _tryReadProviderController();
    if (widget.authController != null) {
      _controller = widget.authController!;
    } else if (widget.authService != null || widget.tokenStorage != null) {
      _localController = AuthController(
        tokenStorage: widget.tokenStorage,
        authService: widget.authService,
      );
      _controller = _localController!;
    } else if (providerController != null) {
      _controller = providerController;
    } else {
      _localController = AuthController();
      _controller = _localController!;
    }

    _controller.addListener(_onAuthStateChanged);
    // Jalankan inisialisasi sesi startup bila masih dalam status checking
    if (_controller.status == AuthStatus.checking) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _controller.initialize();
        }
      });
    }
  }

  AuthController? _tryReadProviderController() {
    try {
      return Provider.of<AuthController>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  void _onAuthStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onAuthStateChanged);
    _localController?.dispose();
    super.dispose();
  }

  Future<void> _handleLogout() async {
    final result = await _controller.logout();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _handleLoginSuccess(UserModel user) {
    _controller.setAuthenticatedUser(user);
  }

  @override
  Widget build(BuildContext context) {
    switch (_controller.status) {
      case AuthStatus.checking:
        return _buildSplashView();

      case AuthStatus.offlineWithToken:
        return OfflineSessionScreen(
          message:
              _controller.offlineErrorMessage ??
              'Tidak dapat terhubung ke server backend.',
          onRetry: () => _controller.initialize(),
          onUpdateBaseUrl: (url) => _controller.updateBaseUrl(url),
          onLogout: _handleLogout,
        );

      case AuthStatus.unauthenticated:
        final notice = _controller.consumeSessionNotice();
        return LoginScreen(
          authService: _controller.authService,
          tokenStorage: _controller.tokenStorage,
          initialNotice: notice,
          onLoginSuccess: _handleLoginSuccess,
        );

      case AuthStatus.authenticated:
        final user = _controller.currentUser;
        if (user == null) {
          return LoginScreen(
            authService: _controller.authService,
            tokenStorage: _controller.tokenStorage,
            onLoginSuccess: _handleLoginSuccess,
          );
        }

        final sharedAttendanceService =
            widget.attendanceService ??
            AttendanceService(apiClient: _controller.apiClient);
        final sharedSummaryService =
            widget.summaryService ??
            AttendanceSummaryService(apiClient: _controller.apiClient);
        final sharedClassificationService =
            widget.classificationService ??
            ClassificationService(apiClient: _controller.apiClient);
        final sharedScheduleHolidayService =
            widget.scheduleHolidayService ??
            ScheduleHolidayService(apiClient: _controller.apiClient);
        final sharedOvertimeService =
            widget.overtimeService ??
            OvertimeService(apiClient: _controller.apiClient);
        final sharedLeaveRequestService =
            widget.leaveRequestService ??
            LeaveRequestService(apiClient: _controller.apiClient);
        final sharedHrDirectoryService =
            widget.hrDirectoryService ??
            HrDirectoryService(apiClient: _controller.apiClient);
        final sharedReportService =
            widget.reportService ??
            ReportService(apiClient: _controller.apiClient);
        final sharedAdminOrgService =
            widget.adminOrganizationService ??
            AdminOrganizationService(apiClient: _controller.apiClient);
        final sharedAdminEmployeeService =
            widget.adminEmployeeService ??
            AdminEmployeeService(apiClient: _controller.apiClient);
        final sharedAdminUserService =
            widget.adminUserService ??
            AdminUserService(apiClient: _controller.apiClient);
        final sharedAdminWorkLocationService =
            widget.adminWorkLocationService ??
            AdminWorkLocationService(apiClient: _controller.apiClient);
        final sharedAdminScheduleService =
            widget.adminScheduleService ??
            AdminScheduleService(apiClient: _controller.apiClient);
        final sharedAdminCalendarService =
            widget.adminCalendarService ??
            AdminCalendarService(apiClient: _controller.apiClient);
        final sharedAdminActivityLogService =
            widget.adminActivityLogService ??
            AdminActivityLogService(apiClient: _controller.apiClient);

        // Routing RBAC eksplisit 3 Role — TIDAK menggunakan `else = karyawan`!
        switch (user.appRole) {
          case AppRole.admin:
            return AdminShell(
              user: user,
              onLogout: _handleLogout,
              onRefreshProfile: _controller.refreshProfile,
              attendanceService: sharedAttendanceService,
              summaryService: sharedSummaryService,
              classificationService: sharedClassificationService,
              reportService: sharedReportService,
              directoryService: sharedHrDirectoryService,
              organizationService: sharedAdminOrgService,
              employeeService: sharedAdminEmployeeService,
              userService: sharedAdminUserService,
              workLocationService: sharedAdminWorkLocationService,
              scheduleService: sharedAdminScheduleService,
              calendarService: sharedAdminCalendarService,
              activityLogService: sharedAdminActivityLogService,
              locationService: widget.locationService,
              authService: _controller.authService,
            );
          case AppRole.hr:
            return HrShell(
              user: user,
              onLogout: _handleLogout,
              onRefreshProfile: _controller.refreshProfile,
              attendanceService: sharedAttendanceService,
              summaryService: sharedSummaryService,
              classificationService: sharedClassificationService,
              directoryService: sharedHrDirectoryService,
              leaveRequestService: sharedLeaveRequestService,
              overtimeService: sharedOvertimeService,
              reportService: sharedReportService,
              authService: _controller.authService,
            );
          case AppRole.karyawan:
            return KaryawanShell(
              user: user,
              onLogout: _handleLogout,
              onRefreshProfile: _controller.refreshProfile,
              attendanceService: sharedAttendanceService,
              locationService: widget.locationService,
              summaryService: sharedSummaryService,
              classificationService: sharedClassificationService,
              scheduleHolidayService: sharedScheduleHolidayService,
              overtimeService: sharedOvertimeService,
              leaveRequestService: sharedLeaveRequestService,
              authService: _controller.authService,
            );
          case AppRole.unknown:
            return AccessDeniedScreen(user: user, onLogout: _handleLogout);
        }
    }
  }

  Widget _buildSplashView() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primarySoft,
                border: Border.all(color: AppColors.primaryBorder, width: 1.5),
                boxShadow: AppShadows.soft,
              ),
              child: const Icon(
                Icons.fingerprint_rounded,
                size: 40,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'Sistem Presensi Karyawan',
              style: AppTypography.pageTitle,
            ),
            const SizedBox(height: 6),
            const Text('Memeriksa sesi login...', style: AppTypography.caption),
            const SizedBox(height: 26),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
