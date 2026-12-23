import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/attendance_summary_model.dart';
import '../../models/department_model.dart';
import '../../models/employee_model.dart';
import '../../models/report_model.dart';
import '../../models/user_model.dart';
import '../../services/hr_directory_service.dart';
import '../../services/report_service.dart';
import '../../widgets/enterprise_components.dart';

/// Halaman Laporan Presensi Bulanan & Ekspor CSV/PDF (Tahap 6D.4).
///
/// Endpoint terverifikasi (`ReportController.php`):
/// - `GET /api/reports/attendances` (`bulan`, `tahun`, `id_department?`, `id_employee?`) — Admin & HR
/// - `GET /api/reports/attendances/export` (`format=csv|pdf`, ...) — KHUSUS HR
///
/// ATURAN RBAC:
/// - HR: melihat laporan, memfilter, dan mengekspor CSV/PDF.
/// - Admin: mode hanya-lihat (read-only) tanpa tombol ekspor.
/// - Karyawan: akses ditolak.
class HrAttendanceReportScreen extends StatefulWidget {
  final UserModel user;
  final ReportService? reportService;
  final HrDirectoryService? directoryService;
  final ReportFileSaver? fileSaver;
  final int? initialMonth;
  final int? initialYear;
  final int pageSize;

  const HrAttendanceReportScreen({
    super.key,
    required this.user,
    this.reportService,
    this.directoryService,
    this.fileSaver,
    this.initialMonth,
    this.initialYear,
    this.pageSize = 10,
  });

  @override
  State<HrAttendanceReportScreen> createState() =>
      _HrAttendanceReportScreenState();
}

class _HrAttendanceReportScreenState extends State<HrAttendanceReportScreen> {
  static const List<String> _monthNames = [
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

  late final ReportService _reportService;
  late final HrDirectoryService _directoryService;
  late final ReportFileSaver _fileSaver;

  late int _selectedMonth;
  late int _selectedYear;
  int? _selectedDepartmentId;
  int? _selectedEmployeeId;

  List<DepartmentModel> _departments = const [];
  List<EmployeeModel> _employees = const [];

  bool _isLoading = true;
  bool _isExporting = false;
  String? _exportingFormat;
  String? _errorMessage;
  AttendanceReportModel? _report;
  int _currentPage = 1;

  bool get _hasAccess => widget.user.isHr || widget.user.isAdmin;
  bool get _canExport => widget.user.isHr;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = widget.initialMonth ?? now.month;
    _selectedYear = widget.initialYear ?? now.year;

    _reportService = widget.reportService ?? ReportService();
    _directoryService = widget.directoryService ?? HrDirectoryService();
    _fileSaver = widget.fileSaver ?? ReportService.saveExportedFile;

    if (_hasAccess) {
      _loadDirectories();
      _loadReport();
    } else {
      _isLoading = false;
    }
  }

  Future<void> _loadDirectories() async {
    final deptRes = await _directoryService.fetchDepartments();
    final empRes = await _directoryService.fetchEmployees();
    if (!mounted) return;
    setState(() {
      if (deptRes.isSuccess) {
        _departments = deptRes.items;
      }
      if (empRes.isSuccess) {
        _employees = empRes.items;
      }
    });
  }

  Future<void> _loadReport({bool resetPage = true}) async {
    if (!_hasAccess) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      if (resetPage) _currentPage = 1;
    });

    final res = await _reportService.fetchAttendanceReport(
      bulan: _selectedMonth,
      tahun: _selectedYear,
      idDepartment: _selectedDepartmentId,
      idEmployee: _selectedEmployeeId,
    );

    if (!mounted) return;

    if (res.isSuccess && res.data != null) {
      setState(() {
        _report = res.data;
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = res.message;
      });
    }
  }

  Future<void> _handleExport(String format) async {
    if (!_canExport || _isExporting) return;

    setState(() {
      _isExporting = true;
      _exportingFormat = format.toUpperCase();
    });

    final res = await _reportService.exportAttendanceReport(
      format: format,
      bulan: _selectedMonth,
      tahun: _selectedYear,
      idDepartment: _selectedDepartmentId,
      idEmployee: _selectedEmployeeId,
    );

    if (!mounted) return;

    if (!res.isSuccess || res.data == null) {
      setState(() {
        _isExporting = false;
        _exportingFormat = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    final file = res.data!;
    String? savedPath;
    String? saveError;
    try {
      savedPath = await _fileSaver(file);
    } catch (e) {
      saveError = 'File berhasil diunduh, namun gagal menyimpan ke perangkat.';
    }

    if (!mounted) return;

    setState(() {
      _isExporting = false;
      _exportingFormat = null;
    });

    if (saveError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(saveError), backgroundColor: AppTheme.errorRed),
      );
    } else if (savedPath != null && savedPath.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Ekspor ${file.filename} (${file.sizeBytes} byte) disimpan.',
          ),
          backgroundColor: AppTheme.successGreen,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Unduhan ${file.filename} siap, penyimpanan dibatalkan pengguna.',
          ),
        ),
      );
    }
  }

  void _resetFilters() {
    final now = DateTime.now();
    setState(() {
      _selectedMonth = widget.initialMonth ?? now.month;
      _selectedYear = widget.initialYear ?? now.year;
      _selectedDepartmentId = null;
      _selectedEmployeeId = null;
    });
    _loadReport(resetPage: true);
  }

  List<AttendanceSummaryModel> get _allRows => _report?.rows ?? const [];

  int get _totalPages {
    final total = _allRows.length;
    if (total == 0) return 1;
    return ((total - 1) ~/ widget.pageSize) + 1;
  }

  List<AttendanceSummaryModel> get _pagedRows {
    final rows = _allRows;
    if (rows.isEmpty) return const [];
    final start = (_currentPage - 1) * widget.pageSize;
    if (start >= rows.length) return const [];
    final end = (start + widget.pageSize).clamp(0, rows.length);
    return rows.sublist(start, end);
  }

  void _showDetailSheet(AttendanceSummaryModel row) {
    final report = _report;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: SingleChildScrollView(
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
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                row.employeeDisplayName,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _buildEmployeeSubtitle(row),
                style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _buildDetailPair(
                'Periode',
                report?.periode ?? row.displayPeriode,
              ),
              _buildDetailPair(
                'Rentang Tanggal',
                report != null
                    ? '${report.tanggalMulai} s.d. ${report.tanggalSelesai}'
                    : '${row.tanggalMulai ?? "-"} s.d. ${row.tanggalSelesai ?? "-"}',
              ),
              const SizedBox(height: 8),
              const Text(
                '5 Fitur Rekapitulasi (Nilai NULL ditampilkan "-")',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 6),
              _buildDetailPair(
                'Jumlah Kehadiran',
                AttendanceSummaryModel.formatNullableInt(row.jumlahKehadiran),
              ),
              _buildDetailPair(
                'Jumlah Izin',
                AttendanceSummaryModel.formatNullableInt(row.jumlahIzin),
              ),
              _buildDetailPair(
                'Jumlah Sakit',
                AttendanceSummaryModel.formatNullableInt(row.jumlahSakit),
              ),
              _buildDetailPair(
                'Hari Kerja Terverifikasi',
                AttendanceSummaryModel.formatNullableInt(
                  row.hariKerjaTerverifikasi,
                ),
              ),
              _buildDetailPair(
                'Persentase Kehadiran',
                row.formattedPersentaseKehadiran,
                bold: true,
              ),
              const SizedBox(height: 8),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              const Text(
                'Informasi Tambahan',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 6),
              _buildDetailPair(
                'Jumlah Keterlambatan',
                AttendanceSummaryModel.formatNullableInt(
                  row.jumlahKeterlambatan,
                ),
              ),
              _buildDetailPair(
                'Jumlah Alpha',
                AttendanceSummaryModel.formatNullableInt(row.jumlahAlpha),
              ),
              _buildDetailPair(
                'Durasi Jam Kerja',
                row.durasiJamKerja == null
                    ? '-'
                    : '${row.durasiJamKerja!.toStringAsFixed(2)} jam',
              ),
              if (row.totalJamLembur != null)
                _buildDetailPair(
                  'Total Jam Lembur',
                  '${row.totalJamLembur!.toStringAsFixed(2)} jam',
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _buildEmployeeSubtitle(AttendanceSummaryModel row) {
    final parts = <String>[];
    final emp = row.employee;
    if (emp?.employeeCode != null && emp!.employeeCode!.isNotEmpty) {
      parts.add(emp.employeeCode!);
    }
    if (emp?.departemen != null && emp!.departemen!.isNotEmpty) {
      parts.add(emp.departemen!);
    }
    if (emp?.jabatan != null && emp!.jabatan!.isNotEmpty) {
      parts.add(emp.jabatan!);
    }
    return parts.isEmpty ? 'ID Karyawan #${row.idEmployee}' : parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasAccess) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        appBar: buildEnterpriseAppBar(title: 'Laporan Presensi Bulanan'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.surfaceWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.errorBorder),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 42,
                    color: AppTheme.errorRed,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Akses Khusus HR / Admin',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Laporan presensi seluruh karyawan hanya dapat diakses oleh role HR atau Admin.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Laporan Presensi Bulanan',
        actions: [
          IconButton(
            tooltip: 'Segarkan',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _isLoading ? null : () => _loadReport(resetPage: false),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadReport(resetPage: false),
        color: AppTheme.primaryNavy,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!_canExport) _buildReadOnlyBanner(),
            _buildFilterCard(),
            const SizedBox(height: 12),
            if (_canExport) ...[_buildExportBar(), const SizedBox(height: 12)],
            _buildContentSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildReadOnlyBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.warningBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.warningBorder),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.visibility_outlined,
            size: 18,
            color: AppTheme.warningAmber,
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Mode Hanya Lihat (Admin): Ekspor laporan CSV/PDF merupakan kewenangan khusus role HR.',
              style: TextStyle(fontSize: 12, color: AppTheme.warningAmber),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterCard() {
    final now = DateTime.now();
    final years = List<int>.generate(6, (i) => now.year - 3 + i);
    if (!years.contains(_selectedYear)) {
      years.add(_selectedYear);
      years.sort();
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.filter_alt_outlined,
                size: 18,
                color: AppTheme.primaryNavy,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Filter Laporan Presensi',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
              ),
              if (_selectedDepartmentId != null || _selectedEmployeeId != null)
                TextButton(
                  onPressed: _resetFilters,
                  child: const Text('Reset', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<int>(
                  initialValue: _selectedMonth,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Bulan',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: List.generate(
                    12,
                    (i) => DropdownMenuItem<int>(
                      value: i + 1,
                      child: Text(_monthNames[i]),
                    ),
                  ),
                  onChanged: (v) {
                    if (v == null || v == _selectedMonth) return;
                    setState(() => _selectedMonth = v);
                    _loadReport(resetPage: true);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int>(
                  initialValue: _selectedYear,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tahun',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: years
                      .map(
                        (y) =>
                            DropdownMenuItem<int>(value: y, child: Text('$y')),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v == null || v == _selectedYear) return;
                    setState(() => _selectedYear = v);
                    _loadReport(resetPage: true);
                  },
                ),
              ),
            ],
          ),
          if (_departments.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int?>(
              initialValue: _selectedDepartmentId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Departemen',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Semua Departemen'),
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
              onChanged: (v) {
                setState(() => _selectedDepartmentId = v);
                _loadReport(resetPage: true);
              },
            ),
          ],
          if (_employees.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int?>(
              initialValue: _selectedEmployeeId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Karyawan',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Semua Karyawan'),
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
              onChanged: (v) {
                setState(() => _selectedEmployeeId = v);
                _loadReport(resetPage: true);
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExportBar() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: _isExporting && _exportingFormat == 'CSV'
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.table_view_outlined, size: 18),
              label: const Text('Ekspor CSV'),
              onPressed: _isExporting ? null : () => _handleExport('csv'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
              ),
              icon: _isExporting && _exportingFormat == 'PDF'
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.surfaceWhite,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('Ekspor PDF'),
              onPressed: _isExporting ? null : () => _handleExport('pdf'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContentSection() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(color: AppTheme.primaryNavy),
        ),
      );
    }

    if (_errorMessage != null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.errorBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.errorBorder),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AppTheme.errorRed,
              size: 36,
            ),
            const SizedBox(height: 10),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppTheme.errorDark),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
              ),
              onPressed: () => _loadReport(resetPage: false),
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      );
    }

    final report = _report;
    if (report == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSummaryCard(report),
        const SizedBox(height: 12),
        if (report.rows.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surfaceWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.borderLight),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.table_chart_outlined,
                  size: 40,
                  color: AppTheme.textMuted,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Belum ada data laporan presensi',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tidak ditemukan rekapitulasi presensi untuk periode ${report.periode}.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          )
        else ...[
          Text(
            'Rincian Rekap Karyawan (${report.rows.length} karyawan)',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
          ),
          const SizedBox(height: 8),
          ..._pagedRows.map(_buildEmployeeRowCard),
          if (_totalPages > 1) _buildPaginationBar(),
        ],
      ],
    );
  }

  Widget _buildSummaryCard(AttendanceReportModel report) {
    final s = report.summary;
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
                  Icons.summarize_outlined,
                  size: 17,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ringkasan Periode ${report.periode}',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${report.tanggalMulai} s.d. ${report.tanggalSelesai}',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              EnterprisePillBadge(
                label: '${s.totalKaryawan} karyawan',
                foregroundColor: AppColors.primary,
                backgroundColor: AppColors.primarySoft,
                borderColor: AppColors.primaryBorder,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildStatChip(
                'Hadir',
                '${s.totalHadir}',
                AppColors.success,
                AppColors.successSoft,
                AppColors.successBorder,
              ),
              _buildStatChip(
                'Terlambat',
                '${s.totalTerlambat}',
                AppColors.warning,
                AppColors.warningSoft,
                AppColors.warningBorder,
              ),
              _buildStatChip(
                'Izin',
                '${s.totalIzin}',
                AppColors.info,
                AppColors.infoSoft,
                AppColors.infoBorder,
              ),
              _buildStatChip(
                'Sakit',
                '${s.totalSakit}',
                const Color(0xFF7C3AED),
                const Color(0xFFF5F3FF),
                const Color(0xFFDDD6FE),
              ),
              _buildStatChip(
                'Alpha',
                '${s.totalAlpha}',
                AppColors.danger,
                AppColors.dangerSoft,
                AppColors.dangerBorder,
              ),
              _buildStatChip(
                'Jam Kerja',
                '${s.totalDurasiJamKerja.toStringAsFixed(1)} jam',
                AppColors.textPrimary,
                AppColors.surfaceSubtle,
                AppColors.border,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip(
    String label,
    String value,
    Color accent,
    Color bgColor,
    Color borderColor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmployeeRowCard(AttendanceSummaryModel row) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => _showDetailSheet(row),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.surfaceWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.employeeDisplayName,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _buildEmployeeSubtitle(row),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryNavy.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      row.formattedPersentaseKehadiran,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildMetricPill(
                    'Hadir',
                    AttendanceSummaryModel.formatNullableInt(
                      row.jumlahKehadiran,
                    ),
                  ),
                  _buildMetricPill(
                    'Telat',
                    AttendanceSummaryModel.formatNullableInt(
                      row.jumlahKeterlambatan,
                    ),
                  ),
                  _buildMetricPill(
                    'Izin',
                    AttendanceSummaryModel.formatNullableInt(row.jumlahIzin),
                  ),
                  _buildMetricPill(
                    'Sakit',
                    AttendanceSummaryModel.formatNullableInt(row.jumlahSakit),
                  ),
                  _buildMetricPill(
                    'Alpha',
                    AttendanceSummaryModel.formatNullableInt(row.jumlahAlpha),
                  ),
                  _buildMetricPill(
                    'Hari Kerja',
                    AttendanceSummaryModel.formatNullableInt(
                      row.hariKerjaTerverifikasi,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetricPill(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.backgroundLight,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppTheme.textDark,
        ),
      ),
    );
  }

  Widget _buildPaginationBar() {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Row(
        children: [
          OutlinedButton(
            onPressed: _currentPage > 1
                ? () => setState(() => _currentPage--)
                : null,
            child: const Text('Sebelumnya'),
          ),
          Expanded(
            child: Text(
              'Hal. $_currentPage / $_totalPages\nTotal ${_allRows.length} data',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
          ),
          OutlinedButton(
            onPressed: _currentPage < _totalPages
                ? () => setState(() => _currentPage++)
                : null,
            child: const Text('Berikutnya'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailPair(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.bold : FontWeight.w600,
                color: AppTheme.primaryNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
