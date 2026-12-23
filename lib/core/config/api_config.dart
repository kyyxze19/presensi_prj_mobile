/// Konfigurasi Endpoint API Backend Laravel (80 routes — Tahap 1–5.1)
class ApiConfig {
  /// Base URL default.
  ///
  /// CATATAN PENTING UNTUK HP ANDROID FISIK:
  /// - `localhost` atau `127.0.0.1` pada HP Android merujuk ke HP itu sendiri, bukan ke PC!
  /// - Untuk HP Android fisik yang terhubung ke jaringan Wi-Fi yang sama dengan PC,
  ///   gunakan IP lokal PC (contoh: `http://192.168.1.157:8000/api`).
  /// - Jika HP terhubung melalui kabel USB dan menjalankan:
  ///   `adb reverse tcp:8000 tcp:8000`
  ///   maka HP dapat mengakses `http://127.0.0.1:8000/api`.
  /// - Untuk Android Emulator, gunakan `http://10.0.2.2:8000/api`.
  static const String defaultBaseUrl = 'http://192.168.1.157:8000/api';

  /// Base URL yang aktif (bisa diubah dinamis dari UI pengaturan server & disimpan lokal)
  static String baseUrl = defaultBaseUrl;

  /// Normalisasi URL agar tidak berakhiran garis miring ganda
  static String normalizeBaseUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  // =========================================================================
  // 1. AUTENTIKASI & PROFIL
  // =========================================================================
  static String get loginUrl => '$baseUrl/login';
  static String get logoutUrl => '$baseUrl/logout';
  static String get userProfileUrl => '$baseUrl/user';
  static String get profileUrl => '$baseUrl/profile';
  static String get updatePasswordUrl => '$baseUrl/profile/password';

  // =========================================================================
  // 2. LOKASI KERJA & GPS/LBS
  // =========================================================================
  static String get workLocationsUrl => '$baseUrl/work-locations';
  static String workLocationDetailUrl(int id) => '$baseUrl/work-locations/$id';
  static String get validateLocationUrl => '$baseUrl/locations/validate';

  // =========================================================================
  // 3. PRESENSI HARIAN
  // =========================================================================
  static String get checkInUrl => '$baseUrl/attendances/check-in';
  static String get checkOutUrl => '$baseUrl/attendances/check-out';
  static String get todayAttendanceUrl => '$baseUrl/attendances/today';
  static String get attendancesUrl => '$baseUrl/attendances';
  static String attendanceDetailUrl(int id) => '$baseUrl/attendances/$id';

  // =========================================================================
  // 4. REKAPITULASI PRESENSI BULANAN
  // =========================================================================
  static String get attendanceSummariesUrl => '$baseUrl/attendance-summaries';
  static String attendanceSummaryDetailUrl(int id) =>
      '$baseUrl/attendance-summaries/$id';
  static String get recalculateAttendanceSummariesUrl =>
      '$baseUrl/attendance-summaries/recalculate';

  // =========================================================================
  // 5. KLASIFIKASI & EVALUASI GAUSSIAN NAIVE BAYES
  // =========================================================================
  static String get classificationsUrl => '$baseUrl/classifications';
  static String classificationDetailUrl(int id) =>
      '$baseUrl/classifications/$id';
  static String get classifyUrl => '$baseUrl/classifications/classify';
  static String get classificationEvaluationUrl =>
      '$baseUrl/classifications/evaluation';

  // =========================================================================
  // 6. ENDPOINT MODUL TAHAP LANJUTAN (6C–6E)
  // =========================================================================
  static String get myScheduleUrl => '$baseUrl/my-schedule';
  static String get leaveRequestsUrl => '$baseUrl/leave-requests';
  static String leaveRequestDetailUrl(int id) => '$baseUrl/leave-requests/$id';
  static String leaveRequestAttachmentUrl(int id) =>
      '$baseUrl/leave-requests/$id/attachment';
  static String leaveRequestApproveUrl(int id) =>
      '$baseUrl/leave-requests/$id/approve';
  static String leaveRequestRejectUrl(int id) =>
      '$baseUrl/leave-requests/$id/reject';
  static String get overtimesUrl => '$baseUrl/overtimes';
  static String overtimeDetailUrl(int id) => '$baseUrl/overtimes/$id';
  static String overtimeApproveUrl(int id) => '$baseUrl/overtimes/$id/approve';
  static String overtimeRejectUrl(int id) => '$baseUrl/overtimes/$id/reject';
  static String get holidaysUrl => '$baseUrl/holidays';
  static String holidayDetailUrl(int id) => '$baseUrl/holidays/$id';
  static String get employeeDayOffsUrl => '$baseUrl/employee-day-offs';
  static String employeeDayOffDetailUrl(int id) =>
      '$baseUrl/employee-day-offs/$id';
  static String get usersUrl => '$baseUrl/users';
  static String userDetailUrl(int id) => '$baseUrl/users/$id';
  static String userStatusUrl(int id) => '$baseUrl/users/$id/status';
  static String get employeesUrl => '$baseUrl/employees';
  static String employeeDetailUrl(int id) => '$baseUrl/employees/$id';
  static String get departmentsUrl => '$baseUrl/departments';
  static String departmentDetailUrl(int id) => '$baseUrl/departments/$id';
  static String get positionsUrl => '$baseUrl/positions';
  static String positionDetailUrl(int id) => '$baseUrl/positions/$id';
  static String get workSchedulesUrl => '$baseUrl/work-schedules';
  static String workScheduleDetailUrl(int id) => '$baseUrl/work-schedules/$id';
  static String get employeeWorkSchedulesUrl =>
      '$baseUrl/employee-work-schedules';
  static String employeeWorkScheduleDetailUrl(int id) =>
      '$baseUrl/employee-work-schedules/$id';
  static String get activityLogsUrl => '$baseUrl/activity-logs';
  static String activityLogDetailUrl(int id) => '$baseUrl/activity-logs/$id';
  static String get reportsAttendancesUrl => '$baseUrl/reports/attendances';
  static String get reportsAttendancesExportUrl =>
      '$baseUrl/reports/attendances/export';
  static String get reportsClassificationsUrl =>
      '$baseUrl/reports/classifications';
  static String get reportsClassificationsExportUrl =>
      '$baseUrl/reports/classifications/export';

  /// Durasi timeout HTTP request default
  static const Duration requestTimeout = Duration(seconds: 12);
}
