import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/employee_model.dart';
import '../../models/overtime_model.dart';
import '../../models/user_model.dart';
import '../../services/hr_directory_service.dart';
import '../../services/overtime_service.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/state_feedback_views.dart';

/// Halaman Persetujuan Lembur HR (`GET /api/overtimes`, `GET /api/overtimes/{id}`,
/// `POST /api/overtimes/{id}/approve`, `POST /api/overtimes/{id}/reject`).
///
/// KETENTUAN RBAC:
/// - Hanya role `hr` yang dapat menyetujui atau menolak lembur (`status_overtime == 'Menunggu'`).
/// - Role `admin` hanya melihat data secara read-only (tanpa tombol `Setujui`/`Tolak`).
/// - Role `karyawan` ditolak pada layar ini (Karyawan memakai `OvertimeHistoryScreen`).
class HrOvertimeApprovalScreen extends StatefulWidget {
  final UserModel user;
  final OvertimeService? overtimeService;
  final HrDirectoryService? directoryService;
  final String initialStatus;

  const HrOvertimeApprovalScreen({
    super.key,
    required this.user,
    this.overtimeService,
    this.directoryService,
    this.initialStatus = 'Semua',
  });

  @override
  State<HrOvertimeApprovalScreen> createState() =>
      _HrOvertimeApprovalScreenState();
}

class _HrOvertimeApprovalScreenState extends State<HrOvertimeApprovalScreen> {
  static const List<String> _statusOptions = [
    'Semua',
    'Menunggu',
    'Disetujui',
    'Ditolak',
  ];

  late final OvertimeService _overtimeService;
  late final HrDirectoryService _directoryService;

  late String _selectedStatus;
  int? _selectedEmployeeId;
  DateTime? _tanggalMulai;
  DateTime? _tanggalSelesai;

  List<EmployeeModel> _employees = const [];
  bool _isLoading = true;
  String? _errorMessage;
  List<OvertimeModel> _items = const [];
  OvertimeSummaryModel? _summary;
  PaginatedMeta? _meta;
  int _currentPage = 1;

  bool get _canAccess => widget.user.isHr || widget.user.isAdmin;
  bool get _canDecide => widget.user.isHr;

  @override
  void initState() {
    super.initState();
    _overtimeService = widget.overtimeService ?? OvertimeService();
    _directoryService = widget.directoryService ?? HrDirectoryService();
    _selectedStatus = widget.initialStatus;

    if (_canAccess) {
      _loadEmployees();
      _loadOvertimes(page: 1);
    } else {
      _isLoading = false;
    }
  }

  Future<void> _loadEmployees() async {
    final res = await _directoryService.fetchEmployees(statusKaryawan: 'Aktif');
    if (!mounted) return;
    if (res.isSuccess) {
      setState(() => _employees = res.items);
    }
  }

  Future<void> _loadOvertimes({int? page}) async {
    if (!_canAccess) return;
    final targetPage = page ?? _currentPage;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _overtimeService.fetchOvertimes(
      status: _selectedStatus == 'Semua' ? null : _selectedStatus,
      idEmployee: _selectedEmployeeId,
      tanggalMulai: _tanggalMulai != null
          ? AppFormatters.toIsoDate(_tanggalMulai!)
          : null,
      tanggalSelesai: _tanggalSelesai != null
          ? AppFormatters.toIsoDate(_tanggalSelesai!)
          : null,
      page: targetPage,
      perPage: 15,
    );

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (result.isSuccess) {
        _items = result.items;
        _summary = result.summary;
        _meta = result.meta;
        _currentPage = result.meta?.currentPage ?? targetPage;
        _errorMessage = null;
      } else {
        _errorMessage = result.message;
      }
    });
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggalMulai ?? DateTime(now.year, now.month, now.day),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Filter Tanggal Mulai',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _tanggalMulai = picked;
      if (_tanggalSelesai != null && _tanggalSelesai!.isBefore(picked)) {
        _tanggalSelesai = picked;
      }
    });
    _loadOvertimes(page: 1);
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final minDate = _tanggalMulai ?? DateTime(2020);
    final initial =
        _tanggalSelesai ??
        _tanggalMulai ??
        DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(minDate) ? minDate : initial,
      firstDate: minDate,
      lastDate: DateTime(2035),
      helpText: 'Filter Tanggal Selesai',
    );
    if (picked == null || !mounted) return;
    setState(() => _tanggalSelesai = picked);
    _loadOvertimes(page: 1);
  }

  void _clearDateFilter() {
    setState(() {
      _tanggalMulai = null;
      _tanggalSelesai = null;
    });
    _loadOvertimes(page: 1);
  }

  void _resetAllFilters() {
    setState(() {
      _selectedStatus = 'Semua';
      _selectedEmployeeId = null;
      _tanggalMulai = null;
      _tanggalSelesai = null;
    });
    _loadOvertimes(page: 1);
  }

  Future<bool> _openApproveDialog(OvertimeModel item) async {
    if (!_canDecide || !item.isPending) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _OvertimeApproveDialog(item: item, service: _overtimeService),
    );
    if (ok == true && mounted) {
      await _loadOvertimes(page: _currentPage);
      return true;
    }
    return false;
  }

  Future<bool> _openRejectDialog(OvertimeModel item) async {
    if (!_canDecide || !item.isPending) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _OvertimeRejectDialog(item: item, service: _overtimeService),
    );
    if (ok == true && mounted) {
      await _loadOvertimes(page: _currentPage);
      return true;
    }
    return false;
  }

  Future<void> _openDetailSheet(OvertimeModel item) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _HrOvertimeDetailSheet(
        initialItem: item,
        service: _overtimeService,
        canDecide: _canDecide,
        onApprove: _openApproveDialog,
        onReject: _openRejectDialog,
      ),
    );
    if (changed == true && mounted) {
      await _loadOvertimes(page: _currentPage);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_canAccess) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        appBar: AppBar(title: const Text('Persetujuan Lembur')),
        body: const AppEmptyView(
          icon: Icons.gpp_bad_outlined,
          title: 'Akses Khusus HR / Admin',
          subtitle: 'Halaman manajemen dan persetujuan lembur karyawan tidak dapat diakses oleh role Karyawan.',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: _canDecide
            ? 'Persetujuan Lembur'
            : 'Monitoring Lembur (Read-Only)',
        subtitle: _canDecide
            ? 'Operasional HR • Verifikasi durasi lembur'
            : 'Mode Read-Only Administrator',
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadOvertimes(page: _currentPage),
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
    final hasDateFilter = _tanggalMulai != null || _tanggalSelesai != null;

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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Text(
                  'Status:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(width: 6),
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
                        _loadOvertimes(page: 1);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _FilterDateTile(
                  label: 'Dari',
                  text: _tanggalMulai != null
                      ? AppFormatters.formatShortDateFromIso(
                          AppFormatters.toIsoDate(_tanggalMulai!),
                        )
                      : 'Semua',
                  onTap: _pickStartDate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FilterDateTile(
                  label: 'Sampai',
                  text: _tanggalSelesai != null
                      ? AppFormatters.formatShortDateFromIso(
                          AppFormatters.toIsoDate(_tanggalSelesai!),
                        )
                      : 'Semua',
                  onTap: _pickEndDate,
                ),
              ),
              if (hasDateFilter) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Hapus filter tanggal',
                  icon: const Icon(
                    Icons.clear_rounded,
                    size: 18,
                    color: AppTheme.errorRed,
                  ),
                  onPressed: _clearDateFilter,
                ),
              ],
            ],
          ),
          if (_employees.isNotEmpty) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              key: ValueKey('ot_emp_$_selectedEmployeeId'),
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
                _loadOvertimes(page: 1);
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const AppLoadingView(message: 'Memuat data lembur karyawan...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Data Lembur',
        message: _errorMessage!,
        onRetry: () => _loadOvertimes(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadOvertimes(page: 1),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            AppEmptyView(
              icon: Icons.more_time_rounded,
              title: 'Tidak Ada Catatan Lembur',
              subtitle: 'Tidak ditemukan catatan lembur karyawan sesuai filter yang dipilih.',
              actionLabel: 'Reset Filter',
              onAction: _resetAllFilters,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadOvertimes(page: _currentPage),
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_summary != null) ...[
            _buildSummaryCard(_summary!),
            const SizedBox(height: 14),
          ],
          if (!_canDecide) ...[
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AppTheme.infoBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.infoBorder),
              ),
              child: const Text(
                'Mode Read-Only: Persetujuan dan penolakan lembur hanya dapat dilakukan oleh role HR.',
                style: TextStyle(fontSize: 12, color: AppTheme.textDark),
              ),
            ),
          ],
          ..._items.map(_buildOvertimeCard),
          if (_meta != null && _meta!.lastPage > 1) _buildPaginationControls(),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(OvertimeSummaryModel summary) {
    return EnterpriseCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: _SummaryItem(
              label: 'Total Catatan',
              value: '${summary.totalRecords}',
            ),
          ),
          Container(width: 1, height: 34, color: AppColors.border),
          const SizedBox(width: 12),
          Expanded(
            child: _SummaryItem(
              label: 'Total Potensi',
              value: summary.formattedTotalPotensi,
            ),
          ),
          Container(width: 1, height: 34, color: AppColors.border),
          const SizedBox(width: 12),
          Expanded(
            child: _SummaryItem(
              label: 'Disetujui',
              value: summary.formattedTotalDisetujui,
              accent: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOvertimeCard(OvertimeModel item) {
    final subtitleParts = [
      if (item.employeeCode != null) item.employeeCode!,
      if (item.departmentName != null) item.departmentName!,
      if (item.positionName != null) item.positionName!,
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
            border: Border.all(
              color: item.isPending
                  ? AppTheme.warningBorder
                  : AppTheme.borderLight,
            ),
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
                          item.displayEmployeeName,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (subtitleParts.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitleParts,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppStatusBadge(label: item.statusOvertime),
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
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.backgroundLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _MiniMetric(
                            label: 'Masuk / Pulang',
                            value:
                                '${item.formattedJamMasukAttendance} - ${item.formattedJamPulangAttendance}',
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _MiniMetric(
                            label: 'Potensi Lembur',
                            value: item.formattedDurasiPotensi,
                          ),
                        ),
                        Expanded(
                          child: _MiniMetric(
                            label: 'Disetujui',
                            value: item.formattedDurasiDisetujui,
                            highlight: item.isApproved,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (item.catatanHr != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: item.isRejected
                        ? AppTheme.errorBg
                        : AppTheme.backgroundLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: item.isRejected
                          ? AppTheme.errorBorder
                          : AppTheme.borderLight,
                    ),
                  ),
                  child: Text(
                    'Catatan: ${item.catatanHr!}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: item.isRejected
                          ? AppTheme.errorDark
                          : AppTheme.textDark,
                    ),
                  ),
                ),
              ],
              if (_canDecide && item.isPending) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                          side: const BorderSide(color: AppTheme.errorBorder),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _openRejectDialog(item),
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const Text('Tolak'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.successGreen,
                          foregroundColor: AppTheme.surfaceWhite,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _openApproveDialog(item),
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text('Setujui'),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 8),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      'Lihat Detail',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AppTheme.primaryNavy,
                    ),
                  ],
                ),
              ],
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
                ? () => _loadOvertimes(page: meta.currentPage - 1)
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
                ? () => _loadOvertimes(page: meta.currentPage + 1)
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

class _FilterDateTile extends StatelessWidget {
  final String label;
  final String text;
  final VoidCallback onTap;

  const _FilterDateTile({
    required this.label,
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppTheme.backgroundLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.borderLight),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.date_range_rounded,
              size: 14,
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
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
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

class _SummaryItem extends StatelessWidget {
  final String label;
  final String value;
  final bool accent;

  const _SummaryItem({
    required this.label,
    required this.value,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: accent ? AppColors.success : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _MiniMetric({
    required this.label,
    required this.value,
    this.highlight = false,
  });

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
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: highlight ? AppTheme.successGreen : AppTheme.primaryNavy,
          ),
        ),
      ],
    );
  }
}

class _OvertimeApproveDialog extends StatefulWidget {
  final OvertimeModel item;
  final OvertimeService service;

  const _OvertimeApproveDialog({required this.item, required this.service});

  @override
  State<_OvertimeApproveDialog> createState() => _OvertimeApproveDialogState();
}

class _OvertimeApproveDialogState extends State<_OvertimeApproveDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _minutesController;
  final _noteController = TextEditingController();

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final initialMinutes = widget.item.durasiPotensiMenit;
    _minutesController = TextEditingController(
      text: initialMinutes != null && initialMinutes > 0
          ? initialMinutes.toString()
          : '',
    );
  }

  @override
  void dispose() {
    _minutesController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _errorMessage = null);

    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;

    final minutes = int.parse(_minutesController.text.trim());
    setState(() => _isSubmitting = true);

    final result = await widget.service.approveOvertime(
      widget.item.idOvertime,
      durasiDisetujuiMenit: minutes,
      maxPotensiMenit: widget.item.durasiPotensiMenit,
      catatanHr: _noteController.text,
    );

    if (!mounted) return;
    if (result.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: AppTheme.successGreen,
          duration: const Duration(seconds: 3),
        ),
      );
      Navigator.of(context).pop(true);
      return;
    }

    setState(() {
      _isSubmitting = false;
      _errorMessage = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxMinutes = widget.item.durasiPotensiMenit;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            color: AppTheme.successGreen,
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Setujui Lembur',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryNavy,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.item.displayEmployeeName} • ${widget.item.formattedTanggal}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Durasi potensi tercatat: ${widget.item.formattedDurasiPotensi}'
                '${maxMinutes != null ? ' ($maxMinutes menit)' : ''}',
                style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('field_durasi_disetujui_menit'),
                controller: _minutesController,
                enabled: !_isSubmitting,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Durasi Disetujui (Menit)',
                  helperText: maxMinutes != null
                      ? 'Minimal 1 menit, maksimal $maxMinutes menit'
                      : 'Minimal 1 menit',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                validator: (val) =>
                    OvertimeApprovalValidator.validateApprovedMinutes(
                      val,
                      maxPotensiMenit: maxMinutes,
                    ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('field_overtime_catatan_hr'),
                controller: _noteController,
                enabled: !_isSubmitting,
                maxLines: 3,
                maxLength: OvertimeApprovalValidator.maxNoteLength,
                decoration: InputDecoration(
                  labelText: 'Catatan HR (Opsional)',
                  hintText: 'Contoh: Disetujui sesuai surat tugas lembur',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                validator: OvertimeApprovalValidator.validateCatatanHr,
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.errorBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.errorBorder),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.errorDark,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.successGreen),
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.surfaceWhite,
                  ),
                )
              : const Text('Konfirmasi Setujui'),
        ),
      ],
    );
  }
}

class _OvertimeRejectDialog extends StatefulWidget {
  final OvertimeModel item;
  final OvertimeService service;

  const _OvertimeRejectDialog({required this.item, required this.service});

  @override
  State<_OvertimeRejectDialog> createState() => _OvertimeRejectDialogState();
}

class _OvertimeRejectDialogState extends State<_OvertimeRejectDialog> {
  final _noteController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final result = await widget.service.rejectOvertime(
      widget.item.idOvertime,
      catatanHr: _noteController.text,
    );

    if (!mounted) return;
    if (result.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: AppTheme.primaryNavy,
          duration: const Duration(seconds: 3),
        ),
      );
      Navigator.of(context).pop(true);
      return;
    }

    setState(() {
      _isSubmitting = false;
      _errorMessage = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.cancel_outlined, color: AppTheme.errorRed),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Tolak Lembur',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryNavy,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Apakah Anda yakin ingin menolak catatan lembur milik ${widget.item.displayEmployeeName} pada ${widget.item.formattedTanggal}?',
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textDark,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Durasi lembur disetujui akan ditetapkan menjadi 0 menit oleh server.',
              style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('field_overtime_reject_catatan_hr'),
              controller: _noteController,
              enabled: !_isSubmitting,
              maxLines: 3,
              maxLength: OvertimeApprovalValidator.maxNoteLength,
              decoration: InputDecoration(
                labelText: 'Catatan HR (Opsional)',
                hintText: 'Contoh: Lembur tidak dilengkapi instruksi kerja',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.errorBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.errorBorder),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.errorDark,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.surfaceWhite,
                  ),
                )
              : const Text('Konfirmasi Tolak'),
        ),
      ],
    );
  }
}

class _HrOvertimeDetailSheet extends StatefulWidget {
  final OvertimeModel initialItem;
  final OvertimeService service;
  final bool canDecide;
  final Future<bool> Function(OvertimeModel item) onApprove;
  final Future<bool> Function(OvertimeModel item) onReject;

  const _HrOvertimeDetailSheet({
    required this.initialItem,
    required this.service,
    required this.canDecide,
    required this.onApprove,
    required this.onReject,
  });

  @override
  State<_HrOvertimeDetailSheet> createState() => _HrOvertimeDetailSheetState();
}

class _HrOvertimeDetailSheetState extends State<_HrOvertimeDetailSheet> {
  late OvertimeModel _item;
  bool _loading = true;
  bool _hasChanged = false;
  String? _warning;

  @override
  void initState() {
    super.initState();
    _item = widget.initialItem;
    _fetchDetail();
  }

  Future<void> _fetchDetail() async {
    if (widget.initialItem.idOvertime <= 0) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    setState(() => _loading = true);
    final res = await widget.service.fetchOvertimeDetail(
      widget.initialItem.idOvertime,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.isSuccess && res.item != null) {
        _item = res.item!;
        _warning = null;
      } else {
        _warning = res.message;
      }
    });
  }

  Future<void> _handleDecision(bool isApprove) async {
    final ok = isApprove
        ? await widget.onApprove(_item)
        : await widget.onReject(_item);
    if (!mounted || !ok) return;
    _hasChanged = true;
    await _fetchDetail();
  }

  @override
  Widget build(BuildContext context) {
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
                    'Detail Catatan Lembur',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppStatusBadge(label: _item.statusOvertime),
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
                    value: _item.displayEmployeeName,
                    boldValue: true,
                  ),
                  if (_item.employeeCode != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Kode Karyawan',
                      value: _item.employeeCode!,
                    ),
                  ],
                  if (_item.departmentName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Departemen',
                      value: _item.departmentName!,
                    ),
                  ],
                  if (_item.positionName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(label: 'Jabatan', value: _item.positionName!),
                  ],
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Tanggal Presensi',
                    value: _item.formattedTanggal,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Jam Masuk Presensi',
                    value: _item.formattedJamMasukAttendance,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Jam Pulang Presensi',
                    value: _item.formattedJamPulangAttendance,
                  ),
                  if (_item.locationName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Lokasi Kantor',
                      value: _item.locationName!,
                    ),
                  ],
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Rentang Potensi',
                    value: _item.formattedRentangJam,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Durasi Potensial',
                    value:
                        '${_item.formattedDurasiPotensi}${_item.durasiPotensiMenit != null ? ' (${_item.durasiPotensiMenit} menit)' : ''}',
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Durasi Disetujui',
                    value:
                        '${_item.formattedDurasiDisetujui}${_item.durasiDisetujuiMenit != null ? ' (${_item.durasiDisetujuiMenit} menit)' : ''}',
                    boldValue: true,
                    valueColor: _item.isApproved
                        ? AppTheme.successGreen
                        : AppTheme.textDark,
                  ),
                  if (_item.approverName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Verifikator',
                      value: _item.approverRole != null
                          ? '${_item.approverName!} (${_item.approverRole!.toUpperCase()})'
                          : _item.approverName!,
                    ),
                  ],
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Catatan HR/Admin',
                    value: _item.catatanHr ?? 'Belum ada catatan',
                  ),
                ],
              ),
            ),
            if (widget.canDecide && _item.isPending) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.errorRed,
                        side: const BorderSide(color: AppTheme.errorBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () => _handleDecision(false),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Tolak'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.successGreen,
                        foregroundColor: AppTheme.surfaceWhite,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () => _handleDecision(true),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Setujui'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                ),
                onPressed: () => Navigator.of(context).pop(_hasChanged),
                child: const Text('Tutup'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
