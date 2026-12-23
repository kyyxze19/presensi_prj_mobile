import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/employee_model.dart';
import '../../models/user_model.dart';
import '../../models/work_schedule_model.dart';
import '../../services/admin/admin_calendar_service.dart';
import '../../services/admin/admin_employee_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';
import '../../widgets/admin/admin_pagination_bar.dart';
import '../../widgets/state_feedback_views.dart';
import 'employee_day_off_form_screen.dart';

/// Halaman Kelola Hari Libur / Override Karyawan khusus Admin
/// (`GET/POST/PUT/DELETE /api/employee-day-offs`).
class AdminEmployeeDayOffsScreen extends StatefulWidget {
  final UserModel user;
  final AdminCalendarService? calendarService;
  final AdminEmployeeService? employeeService;

  const AdminEmployeeDayOffsScreen({
    super.key,
    required this.user,
    this.calendarService,
    this.employeeService,
  });

  @override
  State<AdminEmployeeDayOffsScreen> createState() =>
      _AdminEmployeeDayOffsScreenState();
}

class _AdminEmployeeDayOffsScreenState
    extends State<AdminEmployeeDayOffsScreen> {
  late final AdminCalendarService _calendarService;
  late final AdminEmployeeService _employeeService;

  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  List<EmployeeDayOffModel> _items = const [];
  PaginatedMeta? _meta;

  List<EmployeeModel> _employees = const [];

  int? _employeeFilter;
  String? _tipeFilter;
  String? _startDateFilter;
  String? _endDateFilter;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _calendarService = widget.calendarService ?? AdminCalendarService();
    _employeeService = widget.employeeService ?? AdminEmployeeService();
    if (widget.user.isAdmin) {
      _loadEmployees();
      _loadData();
    } else {
      _isLoading = false;
    }
  }

  Future<void> _loadEmployees() async {
    final res = await _employeeService.fetchEmployees(perPage: 100);
    if (!mounted) return;
    if (res.isSuccess) {
      setState(() => _employees = res.items);
    }
  }

  Future<void> _loadData({int? page}) async {
    if (!widget.user.isAdmin) return;
    final targetPage = page ?? _currentPage;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = targetPage;
    });

    final res = await _calendarService.fetchEmployeeDayOffs(
      idEmployee: _employeeFilter,
      tipeOverride: _tipeFilter,
      tanggalMulai: _startDateFilter,
      tanggalSelesai: _endDateFilter,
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

  Future<void> _pickFilterDate({required bool isStart}) async {
    final currentText = isStart ? _startDateFilter : _endDateFilter;
    final current = currentText != null ? DateTime.tryParse(currentText) : null;
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5),
      helpText: isStart ? 'Pilih Tanggal Mulai' : 'Pilih Tanggal Selesai',
    );
    if (picked == null || !mounted) return;
    final y = picked.year.toString().padLeft(4, '0');
    final m = picked.month.toString().padLeft(2, '0');
    final d = picked.day.toString().padLeft(2, '0');
    final iso = '$y-$m-$d';
    setState(() {
      if (isStart) {
        _startDateFilter = iso;
      } else {
        _endDateFilter = iso;
      }
    });
    _loadData(page: 1);
  }

  void _resetFilters() {
    setState(() {
      _employeeFilter = null;
      _tipeFilter = null;
      _startDateFilter = null;
      _endDateFilter = null;
    });
    _loadData(page: 1);
  }

  Future<void> _openForm({EmployeeDayOffModel? existing}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EmployeeDayOffFormScreen(
          user: widget.user,
          existing: existing,
          calendarService: _calendarService,
          employeeService: _employeeService,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadData(page: existing == null ? 1 : _currentPage);
    }
  }

  Future<void> _showDetail(EmployeeDayOffModel item) async {
    EmployeeDayOffModel detail = item;
    final res = await _calendarService.fetchEmployeeDayOffDetail(item.idDayOff);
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
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                          'Override #${detail.idDayOff}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _overrideBadge(detail.tipeOverride),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _detailRow('Karyawan', detail.employeeDisplayLabel),
              _detailRow(
                'Tanggal',
                '${detail.formattedTanggal} (${detail.tanggal})',
              ),
              _detailRow('Tipe Override', detail.tipeOverride),
              _detailRow(
                'Alasan',
                (detail.alasan != null && detail.alasan!.trim().isNotEmpty)
                    ? detail.alasan!.trim()
                    : '-',
              ),
              if (detail.creatorDisplayLabel != null)
                _detailRow('Dibuat Oleh', detail.creatorDisplayLabel!),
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

  Future<void> _confirmAndDelete(EmployeeDayOffModel item) async {
    if (_isMutating) return;
    final confirmed = await showAdminDeleteConfirmDialog(
      context: context,
      entityLabel: 'Override Karyawan',
      itemName:
          '${item.employeeDisplayLabel} (${item.tanggal} • ${item.tipeOverride})',
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    final res = await _calendarService.deleteEmployeeDayOff(item.idDayOff);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      await _loadData(page: _currentPage);
    } else {
      showAdminErrorSnackBar(context, res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminGuardScaffold(
      user: widget.user,
      title: 'Hari Libur / Override Karyawan',
      subtitle: 'Jadwal OFF & Kerja Khusus • Administrator',
      actions: [
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _isLoading ? null : () => _loadData(page: _currentPage),
        ),
      ],
      primaryActionLabel: 'Tambah Override',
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
    final hasFilter =
        _employeeFilter != null ||
        _tipeFilter != null ||
        _startDateFilter != null ||
        _endDateFilter != null;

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
          DropdownButtonFormField<int?>(
            key: const ValueKey('day_off_filter_employee'),
            initialValue: _employees.any((e) => e.idEmployee == _employeeFilter)
                ? _employeeFilter
                : null,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Filter Karyawan',
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('Semua Karyawan', style: TextStyle(fontSize: 12)),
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
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Tipe:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textMuted,
                ),
              ),
              _tipeChip('Semua', null),
              _tipeChip('OFF', 'OFF'),
              _tipeChip('KERJA', 'KERJA'),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _pickFilterDate(isStart: true),
                icon: const Icon(Icons.date_range_outlined, size: 14),
                label: Text(
                  _startDateFilter ?? 'Mulai',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _pickFilterDate(isStart: false),
                icon: const Icon(Icons.event_outlined, size: 14),
                label: Text(
                  _endDateFilter ?? 'Selesai',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              if (hasFilter)
                TextButton.icon(
                  onPressed: _resetFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                  label: const Text('Reset', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tipeChip(String label, String? value) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: _tipeFilter == value,
      onSelected: (_) {
        if (_tipeFilter == value) return;
        setState(() => _tipeFilter = value);
        _loadData(page: 1);
      },
    );
  }

  Widget _buildListBody() {
    if (_isLoading) {
      return const AppLoadingView(message: 'Memuat data override karyawan...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Override Karyawan',
        message: _errorMessage!,
        onRetry: () => _loadData(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return AppEmptyView(
        icon: Icons.event_busy_outlined,
        title: 'Belum Ada Override Karyawan',
        subtitle:
            (_employeeFilter != null ||
                _tipeFilter != null ||
                _startDateFilter != null ||
                _endDateFilter != null)
            ? 'Tidak ditemukan jadwal override sesuai filter yang dipilih.'
            : 'Tambahkan jadwal OFF atau kerja khusus untuk karyawan tertentu.',
        actionLabel: 'Tambah Override',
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

  Widget _buildCard(EmployeeDayOffModel item) {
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
                  child: Icon(
                    item.isWorkOverride
                        ? Icons.work_history_outlined
                        : Icons.event_busy_rounded,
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
                        '${item.formattedTanggal} (${item.tanggal})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                _overrideBadge(item.tipeOverride),
              ],
            ),
            if (item.alasan != null && item.alasan!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                item.alasan!.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textDark,
                  height: 1.35,
                ),
              ),
            ],
            if (item.creatorDisplayLabel != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline_rounded,
                    size: 13.5,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Dibuat oleh: ${item.creatorDisplayLabel}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 6),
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

  Widget _overrideBadge(String tipe) {
    final isWork = tipe.trim().toUpperCase() == 'KERJA';
    final bg = isWork ? AppTheme.successBg : AppTheme.warningBg;
    final border = isWork ? AppTheme.successBorder : AppTheme.warningBorder;
    final fg = isWork ? AppTheme.successGreen : AppTheme.warningAmber;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Text(
        isWork ? 'KERJA' : 'OFF',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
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
