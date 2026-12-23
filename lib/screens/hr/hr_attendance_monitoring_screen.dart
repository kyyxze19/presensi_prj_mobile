import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/attendance_model.dart';
import '../../models/department_model.dart';
import '../../models/employee_model.dart';
import '../../models/user_model.dart';
import '../../services/attendance_service.dart';
import '../../services/hr_directory_service.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/state_feedback_views.dart';

/// Halaman Monitoring Presensi Harian Operasional — KHUSUS ROLE HR (`role == 'hr'`).
///
/// Endpoint terverifikasi yang digunakan:
/// - `GET /api/attendances` (filter `tanggal_mulai`, `tanggal_selesai`, `status_kehadiran`,
///   `id_department`, `id_employee`, `page`, `per_page`)
/// - `GET /api/attendances/{id}` (detail 1 presensi)
/// - `GET /api/departments` (dropdown filter departemen)
/// - `GET /api/employees` (dropdown & pencarian karyawan via `search` & `id_department`)
///
/// KETENTUAN RBAC & INTEGRITAS DATA:
/// - Hanya role `hr` yang diizinkan mengakses layar monitoring operasional ini.
/// - Tidak ada tombol persetujuan, hitung ulang, atau klasifikasi pada layar ini.
/// - Tidak menampilkan statistik dummy: ringkasan status dihitung jujur dari data respons server.
class HrAttendanceMonitoringScreen extends StatefulWidget {
  final UserModel user;
  final AttendanceService? attendanceService;
  final HrDirectoryService? directoryService;
  final DateTime? initialStartDate;
  final DateTime? initialEndDate;

  const HrAttendanceMonitoringScreen({
    super.key,
    required this.user,
    this.attendanceService,
    this.directoryService,
    this.initialStartDate,
    this.initialEndDate,
  });

  @override
  State<HrAttendanceMonitoringScreen> createState() =>
      _HrAttendanceMonitoringScreenState();
}

class _HrAttendanceMonitoringScreenState
    extends State<HrAttendanceMonitoringScreen> {
  static const List<String> _statusOptions = [
    'Semua',
    'Hadir',
    'Terlambat',
    'Izin',
    'Sakit',
    'Alpha',
  ];

  late final AttendanceService _attendanceService;
  late final HrDirectoryService _directoryService;

  late DateTime _tanggalMulai;
  late DateTime _tanggalSelesai;
  String _selectedStatus = 'Semua';
  int? _selectedDepartmentId;
  int? _selectedEmployeeId;

  List<DepartmentModel> _departments = const [];
  List<EmployeeModel> _employees = const [];
  bool _loadingFilters = false;

  bool _isLoading = true;
  String? _errorMessage;
  List<AttendanceModel> _items = const [];
  PaginatedMeta? _meta;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _tanggalMulai = widget.initialStartDate ?? today;
    _tanggalSelesai = widget.initialEndDate ?? _tanggalMulai;
    _attendanceService = widget.attendanceService ?? AttendanceService();
    _directoryService = widget.directoryService ?? HrDirectoryService();

    if (widget.user.isHr) {
      _loadFilterOptions();
      _loadAttendances(page: 1);
    } else {
      _isLoading = false;
    }
  }

  Future<void> _loadFilterOptions() async {
    setState(() => _loadingFilters = true);
    final results = await Future.wait([
      _directoryService.fetchDepartments(statusDepartemen: 'Aktif'),
      _directoryService.fetchEmployees(
        idDepartment: _selectedDepartmentId,
        statusKaryawan: 'Aktif',
      ),
    ]);

    if (!mounted) return;
    final deptRes = results[0] as DirectoryListResult<DepartmentModel>;
    final empRes = results[1] as DirectoryListResult<EmployeeModel>;

    setState(() {
      _loadingFilters = false;
      if (deptRes.isSuccess) _departments = deptRes.items;
      if (empRes.isSuccess) _employees = empRes.items;
    });
  }

  Future<void> _reloadEmployeesForDepartment(int? idDepartment) async {
    final empRes = await _directoryService.fetchEmployees(
      idDepartment: idDepartment,
      statusKaryawan: 'Aktif',
    );
    if (!mounted) return;
    if (empRes.isSuccess) {
      setState(() {
        _employees = empRes.items;
        if (_selectedEmployeeId != null &&
            !_employees.any((e) => e.idEmployee == _selectedEmployeeId)) {
          _selectedEmployeeId = null;
        }
      });
    }
  }

  Future<void> _loadAttendances({int? page}) async {
    if (!widget.user.isHr) return;
    final targetPage = page ?? _currentPage;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _attendanceService.fetchAttendanceHistory(
      tanggalMulai: AppFormatters.toIsoDate(_tanggalMulai),
      tanggalSelesai: AppFormatters.toIsoDate(_tanggalSelesai),
      statusKehadiran: _selectedStatus == 'Semua' ? null : _selectedStatus,
      idDepartment: _selectedDepartmentId,
      idEmployee: _selectedEmployeeId,
      page: targetPage,
    );

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (result.isSuccess) {
        _items = result.items;
        _meta = result.meta;
        _currentPage = result.meta?.currentPage ?? targetPage;
        _errorMessage = null;
      } else {
        _errorMessage = result.message;
      }
    });
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggalMulai,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Pilih Tanggal Mulai',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _tanggalMulai = picked;
      if (_tanggalSelesai.isBefore(_tanggalMulai)) {
        _tanggalSelesai = _tanggalMulai;
      }
    });
    _loadAttendances(page: 1);
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggalSelesai.isBefore(_tanggalMulai)
          ? _tanggalMulai
          : _tanggalSelesai,
      firstDate: _tanggalMulai,
      lastDate: DateTime(2035),
      helpText: 'Pilih Tanggal Selesai',
    );
    if (picked == null || !mounted) return;
    setState(() => _tanggalSelesai = picked);
    _loadAttendances(page: 1);
  }

  void _applyTodayPreset() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _tanggalMulai = today;
      _tanggalSelesai = today;
    });
    _loadAttendances(page: 1);
  }

  void _applyThisMonthPreset() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 0);
    setState(() {
      _tanggalMulai = start;
      _tanggalSelesai = end;
    });
    _loadAttendances(page: 1);
  }

  Future<void> _openEmployeeSearchDialog() async {
    final selected = await showDialog<EmployeeModel?>(
      context: context,
      builder: (_) => _EmployeeSearchDialog(
        directoryService: _directoryService,
        idDepartment: _selectedDepartmentId,
        initialEmployees: _employees,
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      if (!_employees.any((e) => e.idEmployee == selected.idEmployee)) {
        _employees = [..._employees, selected];
      }
      _selectedEmployeeId = selected.idEmployee;
    });
    _loadAttendances(page: 1);
  }

  void _resetFilters() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _tanggalMulai = today;
      _tanggalSelesai = today;
      _selectedStatus = 'Semua';
      _selectedDepartmentId = null;
      _selectedEmployeeId = null;
    });
    _reloadEmployeesForDepartment(null);
    _loadAttendances(page: 1);
  }

  Future<void> _openDetailSheet(AttendanceModel item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _HrAttendanceDetailSheet(
        initialItem: item,
        attendanceService: _attendanceService,
      ),
    );
  }

  Map<String, int> _computeStatusCounts() {
    final counts = <String, int>{
      'Hadir': 0,
      'Terlambat': 0,
      'Izin': 0,
      'Sakit': 0,
      'Alpha': 0,
    };
    for (final item in _items) {
      final status = item.statusKehadiran.trim();
      if (counts.containsKey(status)) {
        counts[status] = counts[status]! + 1;
      }
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.user.isHr) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        appBar: AppBar(title: const Text('Monitoring Presensi HR')),
        body: const AppEmptyView(
          icon: Icons.gpp_bad_outlined,
          title: 'Akses Khusus Role HR',
          subtitle: 'Halaman monitoring presensi operasional ini hanya dapat diakses oleh pengguna dengan role Human Resources (HR).',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Monitoring Presensi Harian',
        subtitle: 'Operasional HR • Seluruh Karyawan',
        actions: [
          IconButton(
            tooltip: 'Cari karyawan',
            icon: const Icon(Icons.person_search_rounded),
            onPressed: _openEmployeeSearchDialog,
          ),
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadAttendances(page: _currentPage),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterPanel(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilterPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceWhite,
        border: Border(bottom: BorderSide(color: AppTheme.borderLight)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _CompactDateButton(
                  label: 'Dari',
                  dateText: AppFormatters.formatShortDateFromIso(
                    AppFormatters.toIsoDate(_tanggalMulai),
                  ),
                  onTap: _pickStartDate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CompactDateButton(
                  label: 'Sampai',
                  dateText: AppFormatters.formatShortDateFromIso(
                    AppFormatters.toIsoDate(_tanggalSelesai),
                  ),
                  onTap: _pickEndDate,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int?>(
                  key: ValueKey('dept_$_selectedDepartmentId'),
                  initialValue: _selectedDepartmentId,
                  isDense: true,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Departemen',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text(
                        'Semua Departemen',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ..._departments.map(
                      (d) => DropdownMenuItem<int?>(
                        value: d.idDepartment,
                        child: Text(
                          d.namaDepartemen,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedDepartmentId = value;
                      _selectedEmployeeId = null;
                    });
                    _reloadEmployeesForDepartment(value);
                    _loadAttendances(page: 1);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  key: ValueKey('emp_$_selectedEmployeeId'),
                  initialValue: _selectedEmployeeId,
                  isDense: true,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Karyawan',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text(
                        'Semua Karyawan',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ..._employees.map(
                      (e) => DropdownMenuItem<int?>(
                        value: e.idEmployee,
                        child: Text(
                          e.displayLabel,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() => _selectedEmployeeId = value);
                    _loadAttendances(page: 1);
                  },
                ),
              ),
            ],
          ),
          if (_loadingFilters) ...[
            const SizedBox(height: 6),
            const LinearProgressIndicator(
              minHeight: 2,
              color: AppTheme.primaryNavy,
            ),
          ],
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ActionChip(
                  avatar: const Icon(Icons.today_rounded, size: 15),
                  label: const Text(
                    'Hari Ini',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  onPressed: _applyTodayPreset,
                ),
                const SizedBox(width: 6),
                ActionChip(
                  avatar: const Icon(Icons.calendar_month_rounded, size: 15),
                  label: const Text(
                    'Bulan Ini',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  onPressed: _applyThisMonthPreset,
                ),
                const SizedBox(width: 8),
                ..._statusOptions.map((status) {
                  final selected = _selectedStatus == status;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(status),
                      selected: selected,
                      selectedColor: AppTheme.goldLight,
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected
                            ? AppTheme.primaryNavy
                            : AppTheme.textMuted,
                      ),
                      onSelected: (isSel) {
                        if (!isSel || _selectedStatus == status) return;
                        setState(() => _selectedStatus = status);
                        _loadAttendances(page: 1);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const AppLoadingView(
        message: 'Memuat data monitoring presensi...',
      );
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Monitoring Presensi',
        message: _errorMessage!,
        onRetry: () => _loadAttendances(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadAttendances(page: 1),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            AppEmptyView(
              icon: Icons.assignment_late_outlined,
              title: 'Tidak Ada Data Presensi',
              subtitle: 'Belum ada catatan presensi karyawan sesuai rentang tanggal dan filter yang dipilih.',
              actionLabel: 'Reset Filter',
              onAction: _resetFilters,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadAttendances(page: _currentPage),
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _buildSummaryCard(),
          const SizedBox(height: 14),
          ..._items.map(_buildAttendanceCard),
          if (_meta != null && _meta!.lastPage > 1) _buildPaginationControls(),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    final counts = _computeStatusCounts();
    final totalFromServer = _meta?.total ?? _items.length;
    final isPartialPage = _meta != null && _meta!.lastPage > 1;

    return EnterpriseCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Ringkasan Presensi Tercatat',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              EnterprisePillBadge(
                label: 'Total: $totalFromServer',
                foregroundColor: AppColors.primary,
                backgroundColor: AppColors.primarySoft,
                borderColor: AppColors.primaryBorder,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isPartialPage
                ? 'Rincian status di bawah dihitung dari halaman aktif (${_items.length} dari $totalFromServer data).'
                : 'Rincian status dihitung dari seluruh $totalFromServer data sesuai filter aktif.',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              EnterprisePillBadge(
                label: 'Hadir: ${counts['Hadir']!}',
                foregroundColor: AppColors.success,
                backgroundColor: AppColors.successSoft,
                borderColor: AppColors.successBorder,
                icon: Icons.check_circle_outline_rounded,
              ),
              EnterprisePillBadge(
                label: 'Terlambat: ${counts['Terlambat']!}',
                foregroundColor: AppColors.warning,
                backgroundColor: AppColors.warningSoft,
                borderColor: AppColors.warningBorder,
                icon: Icons.schedule_rounded,
              ),
              EnterprisePillBadge(
                label: 'Izin: ${counts['Izin']!}',
                foregroundColor: AppColors.info,
                backgroundColor: AppColors.infoSoft,
                borderColor: AppColors.infoBorder,
                icon: Icons.event_note_outlined,
              ),
              EnterprisePillBadge(
                label: 'Sakit: ${counts['Sakit']!}',
                foregroundColor: const Color(0xFF7C3AED),
                backgroundColor: const Color(0xFFF5F3FF),
                borderColor: const Color(0xFFDDD6FE),
                icon: Icons.medical_services_outlined,
              ),
              EnterprisePillBadge(
                label: 'Alpha: ${counts['Alpha']!}',
                foregroundColor: AppColors.danger,
                backgroundColor: AppColors.dangerSoft,
                borderColor: AppColors.dangerBorder,
                icon: Icons.cancel_outlined,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Catatan: Data karyawan yang belum melakukan presensi tidak disediakan langsung oleh endpoint GET /api/attendances.',
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceCard(AttendanceModel item) {
    final employee = item.employee;
    final employeeTitle =
        employee?.namaKaryawan ?? 'Karyawan #${item.idEmployee}';
    final deptPos = [
      if (employee?.departmentName != null) employee!.departmentName!,
      if (employee?.positionName != null) employee!.positionName!,
    ].join(' • ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _openDetailSheet(item),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.surfaceWhite,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          employeeTitle,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (employee?.employeeCode != null ||
                            deptPos.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (employee?.employeeCode != null)
                                employee!.employeeCode!,
                              if (deptPos.isNotEmpty) deptPos,
                            ].join(' • '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppStatusBadge(label: item.statusKehadiran),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 13.5,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      item.formattedTanggal,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textDark,
                      ),
                    ),
                  ),
                  if (item.hasOvertime)
                    AppStatusBadge(label: 'Lembur: ${item.overtimeStatus!}'),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.backgroundLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _MiniTimeStat(
                        label: 'Masuk',
                        value: item.formattedJamMasuk,
                      ),
                    ),
                    Expanded(
                      child: _MiniTimeStat(
                        label: 'Pulang',
                        value: item.formattedJamPulang,
                      ),
                    ),
                    Expanded(
                      child: _MiniTimeStat(
                        label: 'Durasi',
                        value: item.formattedDurasiKerja,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      item.location?.namaLokasi ?? 'Lokasi tidak tercatat',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
                  const Text(
                    'Detail',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppTheme.primaryNavy,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaginationControls() {
    final meta = _meta!;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Row(
        children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: meta.hasPreviousPage
                ? () => _loadAttendances(page: meta.currentPage - 1)
                : null,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.chevron_left_rounded, size: 16),
                Text('Sebelumnya', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  'Hal. ${meta.currentPage} / ${meta.lastPage}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                Text(
                  'Total ${meta.total} data',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: meta.hasNextPage
                ? () => _loadAttendances(page: meta.currentPage + 1)
                : null,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Berikutnya', style: TextStyle(fontSize: 12)),
                Icon(Icons.chevron_right_rounded, size: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactDateButton extends StatelessWidget {
  final String label;
  final String dateText;
  final VoidCallback onTap;

  const _CompactDateButton({
    required this.label,
    required this.dateText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppTheme.backgroundLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.borderLight),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.date_range_rounded,
              size: 15,
              color: AppTheme.primaryNavy,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  Text(
                    dateText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTimeStat extends StatelessWidget {
  final String label;
  final String value;

  const _MiniTimeStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryNavy,
          ),
        ),
      ],
    );
  }
}

class _EmployeeSearchDialog extends StatefulWidget {
  final HrDirectoryService directoryService;
  final int? idDepartment;
  final List<EmployeeModel> initialEmployees;

  const _EmployeeSearchDialog({
    required this.directoryService,
    required this.idDepartment,
    required this.initialEmployees,
  });

  @override
  State<_EmployeeSearchDialog> createState() => _EmployeeSearchDialogState();
}

class _EmployeeSearchDialogState extends State<_EmployeeSearchDialog> {
  final _searchController = TextEditingController();
  late List<EmployeeModel> _results;
  bool _searching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _results = widget.initialEmployees;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _performSearch() async {
    setState(() {
      _searching = true;
      _error = null;
    });
    final res = await widget.directoryService.fetchEmployees(
      idDepartment: widget.idDepartment,
      search: _searchController.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _searching = false;
      if (res.isSuccess) {
        _results = res.items;
      } else {
        _error = res.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        'Cari Karyawan',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: AppTheme.primaryNavy,
        ),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Nama atau kode karyawan...',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onSubmitted: (_) => _performSearch(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryNavy,
                  ),
                  onPressed: _searching ? null : _performSearch,
                  child: const Text('Cari'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_searching)
              const Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(color: AppTheme.primaryNavy),
              )
            else if (_error != null)
              Text(
                _error!,
                style: const TextStyle(color: AppTheme.errorRed, fontSize: 12),
              )
            else if (_results.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Karyawan tidak ditemukan.',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 12.5),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (ctx, idx) {
                    final emp = _results[idx];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        emp.displayLabel,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: emp.departmentName != null
                          ? Text(
                              emp.departmentName!,
                              style: const TextStyle(fontSize: 11.5),
                            )
                          : null,
                      onTap: () => Navigator.of(ctx).pop(emp),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Tutup'),
        ),
      ],
    );
  }
}

class _HrAttendanceDetailSheet extends StatefulWidget {
  final AttendanceModel initialItem;
  final AttendanceService attendanceService;

  const _HrAttendanceDetailSheet({
    required this.initialItem,
    required this.attendanceService,
  });

  @override
  State<_HrAttendanceDetailSheet> createState() =>
      _HrAttendanceDetailSheetState();
}

class _HrAttendanceDetailSheetState extends State<_HrAttendanceDetailSheet> {
  late AttendanceModel _item;
  bool _loading = true;
  String? _warning;

  @override
  void initState() {
    super.initState();
    _item = widget.initialItem;
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    if (widget.initialItem.idAttendance <= 0) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    final result = await widget.attendanceService.fetchAttendanceDetail(
      widget.initialItem.idAttendance,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess && result.data != null) {
        _item = result.data!;
        _warning = null;
      } else {
        _warning = result.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final emp = _item.employee;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.borderLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Detail Presensi Karyawan',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppStatusBadge(label: _item.statusKehadiran),
              ],
            ),
            if (_loading) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(
                minHeight: 2.5,
                color: AppTheme.primaryNavy,
              ),
            ],
            if (_warning != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: Text(
                  'Menampilkan data ringkas. Detail terbaru gagal dimuat: $_warning',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.warningAmber,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.backgroundLight,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Column(
                children: [
                  DetailInfoRow(
                    label: 'Nama Karyawan',
                    value: emp?.namaKaryawan ?? 'Karyawan #${_item.idEmployee}',
                    boldValue: true,
                  ),
                  if (emp?.employeeCode != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Kode Karyawan',
                      value: emp!.employeeCode!,
                    ),
                  ],
                  if (emp?.departmentName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Departemen',
                      value: emp!.departmentName!,
                    ),
                  ],
                  if (emp?.positionName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(label: 'Jabatan', value: emp!.positionName!),
                  ],
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Tanggal Presensi',
                    value: _item.formattedTanggal,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Jam Masuk',
                    value: _item.formattedJamMasuk,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Jam Pulang',
                    value: _item.formattedJamPulang,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Durasi Kerja',
                    value: _item.formattedDurasiKerja,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Lokasi Kantor',
                    value: _item.location?.namaLokasi ?? '-',
                  ),
                  if (_item.jarakMasukMeter != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Jarak dari Kantor',
                      value:
                          '${_item.jarakMasukMeter!.toStringAsFixed(1)} meter',
                    ),
                  ],
                  if (_item.latitudeMasuk != null &&
                      _item.longitudeMasuk != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Koordinat Masuk',
                      value:
                          '${_item.latitudeMasuk!.toStringAsFixed(6)}, ${_item.longitudeMasuk!.toStringAsFixed(6)}',
                    ),
                  ],
                  if (_item.latitudePulang != null &&
                      _item.longitudePulang != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Koordinat Pulang',
                      value:
                          '${_item.latitudePulang!.toStringAsFixed(6)}, ${_item.longitudePulang!.toStringAsFixed(6)}',
                    ),
                  ],
                  if (_item.keterangan != null &&
                      _item.keterangan!.trim().isNotEmpty) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Keterangan',
                      value: _item.keterangan!.trim(),
                    ),
                  ],
                  if (_item.hasOvertime) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Status Lembur',
                      value: _item.overtimeStatus!,
                      boldValue: true,
                    ),
                    if (_item.overtimePotensiMenit != null) ...[
                      const Divider(height: 10),
                      DetailInfoRow(
                        label: 'Potensi Lembur',
                        value: AppFormatters.formatDurationMinutes(
                          _item.overtimePotensiMenit,
                        ),
                      ),
                    ],
                    if (_item.overtimeDisetujuiMenit != null) ...[
                      const Divider(height: 10),
                      DetailInfoRow(
                        label: 'Lembur Disetujui',
                        value: AppFormatters.formatDurationMinutes(
                          _item.overtimeDisetujuiMenit,
                        ),
                      ),
                    ],
                    if (_item.overtimeCatatan != null &&
                        _item.overtimeCatatan!.trim().isNotEmpty) ...[
                      const Divider(height: 10),
                      DetailInfoRow(
                        label: 'Catatan Lembur',
                        value: _item.overtimeCatatan!.trim(),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Tutup'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
