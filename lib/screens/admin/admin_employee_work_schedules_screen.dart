import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/employee_model.dart';
import '../../models/employee_work_schedule_model.dart';
import '../../models/user_model.dart';
import '../../models/work_schedule_model.dart';
import '../../services/admin/admin_employee_service.dart';
import '../../services/admin/admin_schedule_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';
import '../../widgets/admin/admin_pagination_bar.dart';
import '../../widgets/state_feedback_views.dart';
import 'employee_work_schedule_form_screen.dart';

/// Halaman Kelola Penempatan Jadwal Karyawan khusus Admin
/// (`GET/POST/PUT/DELETE /api/employee-work-schedules`).
class AdminEmployeeWorkSchedulesScreen extends StatefulWidget {
  final UserModel user;
  final AdminScheduleService? scheduleService;
  final AdminEmployeeService? employeeService;

  const AdminEmployeeWorkSchedulesScreen({
    super.key,
    required this.user,
    this.scheduleService,
    this.employeeService,
  });

  @override
  State<AdminEmployeeWorkSchedulesScreen> createState() =>
      _AdminEmployeeWorkSchedulesScreenState();
}

class _AdminEmployeeWorkSchedulesScreenState
    extends State<AdminEmployeeWorkSchedulesScreen> {
  late final AdminScheduleService _scheduleService;
  late final AdminEmployeeService _employeeService;

  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  List<EmployeeWorkScheduleModel> _items = const [];
  PaginatedMeta? _meta;

  List<EmployeeModel> _employees = const [];
  List<WorkScheduleModel> _schedules = const [];

  int? _employeeFilter;
  int? _scheduleFilter;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _scheduleService = widget.scheduleService ?? AdminScheduleService();
    _employeeService = widget.employeeService ?? AdminEmployeeService();
    if (widget.user.isAdmin) {
      _loadFilterOptions();
      _loadData();
    } else {
      _isLoading = false;
    }
  }

  Future<void> _loadFilterOptions() async {
    final empRes = await _employeeService.fetchEmployees(perPage: 100);
    final schedRes = await _scheduleService.fetchWorkSchedules(perPage: 100);
    if (!mounted) return;
    setState(() {
      if (empRes.isSuccess) _employees = empRes.items;
      if (schedRes.isSuccess) _schedules = schedRes.items;
    });
  }

  Future<void> _loadData({int? page}) async {
    if (!widget.user.isAdmin) return;
    final targetPage = page ?? _currentPage;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = targetPage;
    });

    final res = await _scheduleService.fetchEmployeeWorkSchedules(
      idEmployee: _employeeFilter,
      idSchedule: _scheduleFilter,
      page: targetPage,
    );

    if (!mounted) return;

    if (res.isSuccess) {
      setState(() {
        _items = res.items;
        _meta = res.meta;
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = res.message;
      });
    }
  }

  Future<void> _openForm({EmployeeWorkScheduleModel? existing}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EmployeeWorkScheduleFormScreen(
          user: widget.user,
          existing: existing,
          scheduleService: _scheduleService,
          employeeService: _employeeService,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadData(page: existing == null ? 1 : _currentPage);
    }
  }

  Future<void> _showDetail(EmployeeWorkScheduleModel item) async {
    EmployeeWorkScheduleModel detail = item;
    final res = await _scheduleService.fetchEmployeeWorkScheduleDetail(item.id);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      detail = res.data!;
    }

    await showModalBottomSheet<void>(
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
                detail.employeeDisplayLabel,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Penempatan #${detail.id}',
                style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _detailRow('Karyawan', detail.employeeDisplayLabel),
              _detailRow('Jadwal Kerja', detail.scheduleDisplayName),
              if (detail.workSchedule != null) ...[
                _detailRow('Tipe Jadwal', detail.workSchedule!.tipeJadwalLabel),
                _detailRow('Jam Kerja', detail.workSchedule!.formattedJamKerja),
                if (detail.workSchedule!.hariKerja.isNotEmpty)
                  _detailRow(
                    'Hari Kerja',
                    detail.workSchedule!.hariKerja.join(', '),
                  ),
              ],
              _detailRow('Berlaku Mulai', detail.berlakuMulai),
              _detailRow(
                'Berlaku Sampai',
                detail.berlakuSampai ?? 'Seterusnya (Aktif)',
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openForm(existing: detail);
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.errorRed,
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _confirmAndDelete(detail);
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Hapus'),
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

  Future<void> _confirmAndDelete(EmployeeWorkScheduleModel item) async {
    if (_isMutating) return;
    final confirmed = await showAdminDeleteConfirmDialog(
      context: context,
      entityLabel: 'Penempatan Jadwal',
      itemName: '${item.employeeDisplayLabel} (${item.scheduleDisplayName})',
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    final res = await _scheduleService.deleteEmployeeWorkSchedule(item.id);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      await _loadData(page: _currentPage);
    } else {
      showAdminErrorSnackBar(context, res.message);
    }
  }

  void _resetFilters() {
    setState(() {
      _employeeFilter = null;
      _scheduleFilter = null;
    });
    _loadData(page: 1);
  }

  @override
  Widget build(BuildContext context) {
    return AdminGuardScaffold(
      user: widget.user,
      title: 'Penempatan Jadwal Karyawan',
      subtitle: 'Operasional Jadwal • Administrator',
      actions: [
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _isLoading ? null : () => _loadData(page: _currentPage),
        ),
      ],
      primaryActionLabel: 'Tambah Penempatan',
      primaryActionIcon: Icons.add_rounded,
      onPrimaryAction: _isMutating ? null : () => _openForm(),
      body: Column(
        children: [
          _buildFilterBar(),
          if (_isMutating)
            const LinearProgressIndicator(color: AppTheme.primaryNavy),
          Expanded(child: _buildListBody()),
        ],
      ),
      bottomNavigationBar: _meta != null && _meta!.lastPage > 1
          ? SafeArea(
              top: false,
              child: AdminPaginationBar(
                meta: _meta!,
                isLoading: _isLoading,
                onPageChanged: (page) => _loadData(page: page),
              ),
            )
          : null,
    );
  }

  Widget _buildFilterBar() {
    final hasFilter = _employeeFilter != null || _scheduleFilter != null;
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
                child: DropdownButtonFormField<int?>(
                  key: const ValueKey('ews_filter_employee_dropdown'),
                  initialValue:
                      _employees.any((e) => e.idEmployee == _employeeFilter)
                      ? _employeeFilter
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Filter Karyawan',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text(
                        'Semua Karyawan',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    ..._employees.map(
                      (emp) => DropdownMenuItem<int?>(
                        value: emp.idEmployee,
                        child: Text(
                          emp.displayLabel,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (_employeeFilter == val) return;
                    setState(() => _employeeFilter = val);
                    _loadData(page: 1);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  key: const ValueKey('ews_filter_schedule_dropdown'),
                  initialValue:
                      _schedules.any((s) => s.idSchedule == _scheduleFilter)
                      ? _scheduleFilter
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Filter Jadwal',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text(
                        'Semua Jadwal',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    ..._schedules.map(
                      (s) => DropdownMenuItem<int?>(
                        value: s.idSchedule,
                        child: Text(
                          s.namaJadwal,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (_scheduleFilter == val) return;
                    setState(() => _scheduleFilter = val);
                    _loadData(page: 1);
                  },
                ),
              ),
            ],
          ),
          if (hasFilter) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _resetFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                label: const Text(
                  'Reset Filter',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildListBody() {
    if (_isLoading) {
      return const AppLoadingView(
        message: 'Memuat penempatan jadwal karyawan...',
      );
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Penempatan Jadwal',
        message: _errorMessage!,
        onRetry: () => _loadData(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return AppEmptyView(
        icon: Icons.event_note_outlined,
        title: 'Belum Ada Penempatan Jadwal',
        subtitle: (_employeeFilter != null || _scheduleFilter != null)
            ? 'Tidak ditemukan penempatan jadwal untuk filter yang dipilih.'
            : 'Tetapkan jadwal kerja bagi karyawan perusahaan.',
        actionLabel: 'Tambah Penempatan',
        onAction: () => _openForm(),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadData(page: _currentPage),
      color: AppTheme.primaryNavy,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) => _buildCard(_items[index]),
      ),
    );
  }

  Widget _buildCard(EmployeeWorkScheduleModel item) {
    final schedule = item.workSchedule;

    return InkWell(
      onTap: () => _showDetail(item),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.event_available_rounded,
                    size: 20,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.employeeDisplayLabel,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.scheduleDisplayName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textDark,
                        ),
                      ),
                    ],
                  ),
                ),
                if (schedule != null)
                  AdminStatusBadge(status: schedule.statusJadwal),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.date_range_outlined,
                  size: 14,
                  color: AppTheme.textMuted,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    item.formattedRange,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            if (schedule != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.access_time_outlined,
                    size: 14,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${schedule.tipeJadwalLabel} • ${schedule.formattedJamKerja}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: _isMutating
                      ? null
                      : () => _openForm(existing: item),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.errorRed,
                  ),
                  onPressed: _isMutating ? null : () => _confirmAndDelete(item),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text('Hapus'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.primaryNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
