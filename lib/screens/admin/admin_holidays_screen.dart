import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/holiday_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_calendar_service.dart';
import '../../services/admin/admin_organization_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';
import '../../widgets/admin/admin_pagination_bar.dart';
import '../../widgets/state_feedback_views.dart';
import 'holiday_form_screen.dart';

/// Halaman Kelola Hari Libur Nasional/Perusahaan khusus Admin
/// (`GET/POST/PUT/DELETE /api/holidays`).
///
/// Hanya mengirim filter yang didukung backend: `tahun`, `bulan`, `status_libur`,
/// `page`, `per_page`.
class AdminHolidaysScreen extends StatefulWidget {
  final UserModel user;
  final AdminCalendarService? calendarService;
  final AdminOrganizationService? organizationService;

  const AdminHolidaysScreen({
    super.key,
    required this.user,
    this.calendarService,
    this.organizationService,
  });

  @override
  State<AdminHolidaysScreen> createState() => _AdminHolidaysScreenState();
}

class _AdminHolidaysScreenState extends State<AdminHolidaysScreen> {
  late final AdminCalendarService _calendarService;
  late final AdminOrganizationService _organizationService;

  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  List<HolidayModel> _items = const [];
  PaginatedMeta? _meta;

  int? _yearFilter;
  int? _monthFilter;
  String? _statusFilter;
  int _currentPage = 1;

  List<int> get _yearOptions {
    final nowYear = DateTime.now().year;
    return [for (var y = nowYear - 2; y <= nowYear + 2; y++) y];
  }

  @override
  void initState() {
    super.initState();
    _calendarService = widget.calendarService ?? AdminCalendarService();
    _organizationService =
        widget.organizationService ?? AdminOrganizationService();
    if (widget.user.isAdmin) {
      _loadData();
    } else {
      _isLoading = false;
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

    final res = await _calendarService.fetchHolidays(
      tahun: _yearFilter,
      bulan: _monthFilter,
      statusLibur: _statusFilter,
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

  Future<void> _openForm({HolidayModel? existing}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => HolidayFormScreen(
          user: widget.user,
          existing: existing,
          calendarService: _calendarService,
          organizationService: _organizationService,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadData(page: existing == null ? 1 : _currentPage);
    }
  }

  Future<void> _showDetail(HolidayModel item) async {
    HolidayModel detail = item;
    final res = await _calendarService.fetchHolidayDetail(item.idHoliday);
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
                          detail.namaLibur,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${detail.formattedTanggal} • ID #${detail.idHoliday}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdminStatusBadge(status: detail.statusLibur),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _detailRow('Tanggal', detail.tanggal),
              _detailRow('Jenis Libur', detail.jenisLibur ?? '-'),
              _detailRow('Berlaku Untuk', detail.berlakuUntukLabel),
              _detailRow('Status', detail.statusLibur),
              _detailRow(
                'Keterangan',
                (detail.keterangan != null &&
                        detail.keterangan!.trim().isNotEmpty)
                    ? detail.keterangan!.trim()
                    : '-',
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

  Future<void> _confirmAndDelete(HolidayModel item) async {
    if (_isMutating) return;
    final confirmed = await showAdminDeleteConfirmDialog(
      context: context,
      entityLabel: 'Hari Libur',
      itemName: '${item.namaLibur} (${item.tanggal})',
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    final res = await _calendarService.deleteHoliday(item.idHoliday);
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
      _yearFilter = null;
      _monthFilter = null;
      _statusFilter = null;
    });
    _loadData(page: 1);
  }

  @override
  Widget build(BuildContext context) {
    return AdminGuardScaffold(
      user: widget.user,
      title: 'Kelola Hari Libur',
      subtitle: 'Kalender Nasional & Perusahaan • Administrator',
      actions: [
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _isLoading ? null : () => _loadData(page: _currentPage),
        ),
      ],
      primaryActionLabel: 'Tambah Hari Libur',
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
        _yearFilter != null || _monthFilter != null || _statusFilter != null;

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
                  key: const ValueKey('holiday_filter_year'),
                  initialValue: _yearFilter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tahun',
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
                        'Semua Tahun',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    ..._yearOptions.map(
                      (y) => DropdownMenuItem<int?>(
                        value: y,
                        child: Text('$y', style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (_yearFilter == val) return;
                    setState(() => _yearFilter = val);
                    _loadData(page: 1);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  key: const ValueKey('holiday_filter_month'),
                  initialValue: _monthFilter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Bulan',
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
                        'Semua Bulan',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    for (var m = 1; m <= 12; m++)
                      DropdownMenuItem<int?>(
                        value: m,
                        child: Text(
                          AppFormatters.indonesianMonths[m - 1],
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                  onChanged: (val) {
                    if (_monthFilter == val) return;
                    setState(() => _monthFilter = val);
                    _loadData(page: 1);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Status:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textMuted,
                ),
              ),
              _statusChip('Semua', null),
              _statusChip('Aktif', 'Aktif'),
              _statusChip('Tidak Aktif', 'Tidak Aktif'),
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

  Widget _statusChip(String label, String? value) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: _statusFilter == value,
      onSelected: (_) {
        if (_statusFilter == value) return;
        setState(() => _statusFilter = value);
        _loadData(page: 1);
      },
    );
  }

  Widget _buildListBody() {
    if (_isLoading) {
      return const AppLoadingView(message: 'Memuat daftar hari libur...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Hari Libur',
        message: _errorMessage!,
        onRetry: () => _loadData(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return AppEmptyView(
        icon: Icons.celebration_outlined,
        title: 'Belum Ada Data Hari Libur',
        subtitle:
            (_yearFilter != null ||
                _monthFilter != null ||
                _statusFilter != null)
            ? 'Tidak ditemukan hari libur untuk filter yang dipilih.'
            : 'Tambahkan kalender hari libur nasional, cuti bersama, atau perusahaan.',
        actionLabel: 'Tambah Hari Libur',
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

  Widget _buildCard(HolidayModel item) {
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
                    Icons.event_rounded,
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
                        item.namaLibur,
                        style: const TextStyle(
                          fontSize: 15,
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
                AdminStatusBadge(status: item.statusLibur),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (item.jenisLibur != null && item.jenisLibur!.isNotEmpty)
                  _infoBadge(item.jenisLibur!, AppTheme.primaryNavy),
                _infoBadge(item.berlakuUntukLabel, AppTheme.warningAmber),
              ],
            ),
            if (item.keterangan != null &&
                item.keterangan!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                item.keterangan!.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textDark,
                  height: 1.35,
                ),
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

  Widget _infoBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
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
