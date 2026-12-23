import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/activity_log_model.dart';
import '../../models/admin_user_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_activity_log_service.dart';
import '../../services/admin/admin_user_service.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';
import '../../widgets/admin/admin_pagination_bar.dart';
import '../../widgets/state_feedback_views.dart';

/// Halaman Activity Logs (Audit Trail) khusus Admin — READ-ONLY.
///
/// Endpoint terverifikasi (`ActivityLogController.php`):
/// - `GET /api/activity-logs`
/// - `GET /api/activity-logs/{id}`
///
/// Tidak menyediakan aksi POST, PUT, PATCH, DELETE, maupun export.
class AdminActivityLogsScreen extends StatefulWidget {
  final UserModel user;
  final AdminActivityLogService? activityLogService;
  final AdminUserService? userService;

  const AdminActivityLogsScreen({
    super.key,
    required this.user,
    this.activityLogService,
    this.userService,
  });

  @override
  State<AdminActivityLogsScreen> createState() =>
      _AdminActivityLogsScreenState();
}

class _AdminActivityLogsScreenState extends State<AdminActivityLogsScreen> {
  late final AdminActivityLogService _activityLogService;
  late final AdminUserService _userService;

  final _modulController = TextEditingController();
  final _aksiController = TextEditingController();

  bool _isLoading = true;
  bool _showAdvancedFilters = false;
  String? _errorMessage;
  List<ActivityLogModel> _items = const [];
  PaginatedMeta? _meta;

  List<AdminUserModel> _users = const [];

  String? _roleFilter;
  int? _userIdFilter;
  String? _startDateFilter;
  String? _endDateFilter;
  String? _appliedModul;
  String? _appliedAksi;
  int _currentPage = 1;

  bool get _hasAnyFilter =>
      _roleFilter != null ||
      _userIdFilter != null ||
      _startDateFilter != null ||
      _endDateFilter != null ||
      (_appliedModul != null && _appliedModul!.isNotEmpty) ||
      (_appliedAksi != null && _appliedAksi!.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _activityLogService =
        widget.activityLogService ?? AdminActivityLogService();
    _userService = widget.userService ?? AdminUserService();

    if (widget.user.isAdmin) {
      _loadUsers();
      _loadData();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _modulController.dispose();
    _aksiController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    final res = await _userService.fetchUsers(perPage: 100);
    if (!mounted) return;
    if (res.isSuccess) {
      setState(() => _users = res.items);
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

    final res = await _activityLogService.fetchActivityLogs(
      modul: _appliedModul,
      aksi: _appliedAksi,
      idUser: _userIdFilter,
      role: _roleFilter,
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

  void _applyTextFilters() {
    setState(() {
      final m = _modulController.text.trim();
      final a = _aksiController.text.trim();
      _appliedModul = m.isEmpty ? null : m;
      _appliedAksi = a.isEmpty ? null : a;
    });
    _loadData(page: 1);
  }

  Future<void> _pickFilterDate({required bool isStart}) async {
    final currentText = isStart ? _startDateFilter : _endDateFilter;
    final current = currentText != null ? DateTime.tryParse(currentText) : null;
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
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
    _modulController.clear();
    _aksiController.clear();
    setState(() {
      _roleFilter = null;
      _userIdFilter = null;
      _startDateFilter = null;
      _endDateFilter = null;
      _appliedModul = null;
      _appliedAksi = null;
    });
    _loadData(page: 1);
  }

  Future<void> _showDetail(ActivityLogModel item) async {
    ActivityLogModel detail = item;
    final res = await _activityLogService.fetchActivityLogDetail(item.idLog);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      detail = res.data!;
    }

    String? formattedMetadata;
    if (detail.hasMetadata) {
      try {
        formattedMetadata = const JsonEncoder.withIndent('  ')
            .convert(detail.metadata);
      } catch (_) {
        formattedMetadata = detail.metadata.toString();
      }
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
                          detail.aksi,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Log #${detail.idLog} • Modul: ${detail.modul}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _roleBadge(detail.effectiveRole, detail.roleLabel),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _detailRow('Pengguna', detail.actorDisplayLabel),
              if (detail.idUser != null)
                _detailRow('ID Pengguna', '#${detail.idUser}'),
              _detailRow('Role', detail.roleLabel),
              _detailRow('Modul', detail.modul),
              _detailRow('Aksi', detail.aksi),
              _detailRow('Waktu', detail.formattedCreatedAt),
              if (detail.shortTargetType != null || detail.targetId != null)
                _detailRow(
                  'Target',
                  [
                    if (detail.shortTargetType != null) detail.shortTargetType!,
                    if (detail.targetId != null) '#${detail.targetId}',
                  ].join(' '),
                ),
              if (detail.ipAddress != null)
                _detailRow('IP Address', detail.ipAddress!),
              if (detail.deskripsi != null) ...[
                const SizedBox(height: 8),
                const Text(
                  'Deskripsi',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.backgroundLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderLight),
                  ),
                  child: Text(
                    detail.deskripsi!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textDark,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              if (detail.userAgent != null) ...[
                const SizedBox(height: 8),
                _detailRow('User Agent', detail.userAgent!),
              ],
              if (formattedMetadata != null) ...[
                const SizedBox(height: 10),
                const Text(
                  'Metadata',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.backgroundLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderLight),
                  ),
                  child: Text(
                    formattedMetadata,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontFamily: 'monospace',
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminGuardScaffold(
      user: widget.user,
      title: 'Activity Logs',
      subtitle: 'Audit Trail Sistem (Read-Only) • Administrator',
      actions: [
        IconButton(
          tooltip: 'Filter Lanjutan',
          icon: Icon(
            _showAdvancedFilters
                ? Icons.filter_list_off_rounded
                : Icons.filter_list_rounded,
          ),
          onPressed: () =>
              setState(() => _showAdvancedFilters = !_showAdvancedFilters),
        ),
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _isLoading ? null : () => _loadData(page: _currentPage),
        ),
      ],
      body: Column(
        children: [
          _buildFilterBar(),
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
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Role:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textMuted,
                ),
              ),
              _roleChip('Semua', null),
              _roleChip('Admin', 'admin'),
              _roleChip('HR', 'hr'),
              _roleChip('Karyawan', 'karyawan'),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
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
              TextButton.icon(
                key: const ValueKey('activity_log_toggle_advanced'),
                onPressed: () => setState(
                  () => _showAdvancedFilters = !_showAdvancedFilters,
                ),
                icon: Icon(
                  _showAdvancedFilters
                      ? Icons.expand_less_rounded
                      : Icons.tune_rounded,
                  size: 16,
                ),
                label: Text(
                  _showAdvancedFilters ? 'Sembunyikan' : 'Modul / Aksi / User',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              if (_hasAnyFilter)
                TextButton.icon(
                  onPressed: _resetFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                  label: const Text('Reset', style: TextStyle(fontSize: 11.5)),
                ),
            ],
          ),
          if (_showAdvancedFilters) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              key: const ValueKey('activity_log_filter_user'),
              initialValue: _users.any((u) => u.idUser == _userIdFilter)
                  ? _userIdFilter
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Filter Pengguna (id_user)',
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Semua Pengguna', style: TextStyle(fontSize: 12)),
                ),
                ..._users.map(
                  (u) => DropdownMenuItem<int?>(
                    value: u.idUser,
                    child: Text(
                      '${u.username} (${u.role})',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
              onChanged: (val) {
                if (_userIdFilter == val) return;
                setState(() => _userIdFilter = val);
                _loadData(page: 1);
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('activity_log_filter_modul'),
                    controller: _modulController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _applyTextFilters(),
                    decoration: const InputDecoration(
                      labelText: 'Modul',
                      hintText: 'Contoh: auth, holidays',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const ValueKey('activity_log_filter_aksi'),
                    controller: _aksiController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _applyTextFilters(),
                    decoration: const InputDecoration(
                      labelText: 'Aksi',
                      hintText: 'Contoh: auth.login',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('activity_log_apply_filter'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryNavy,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  onPressed: _applyTextFilters,
                  child: const Text('Terapkan', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _roleChip(String label, String? value) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: _roleFilter == value,
      onSelected: (_) {
        if (_roleFilter == value) return;
        setState(() => _roleFilter = value);
        _loadData(page: 1);
      },
    );
  }

  Widget _buildListBody() {
    if (_isLoading) {
      return const AppLoadingView(message: 'Memuat activity logs sistem...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Activity Logs',
        message: _errorMessage!,
        onRetry: () => _loadData(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return AppEmptyView(
        icon: Icons.history_rounded,
        title: 'Belum Ada Activity Log',
        subtitle: _hasAnyFilter
            ? 'Tidak ditemukan log aktivitas sesuai filter yang dipilih.'
            : 'Aktivitas autentikasi dan mutasi data sistem akan tercatat di sini secara otomatis.',
        actionLabel: _hasAnyFilter ? 'Reset Filter' : 'Muat Ulang',
        onAction: _hasAnyFilter
            ? _resetFilters
            : () => _loadData(page: _currentPage),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadData(page: _currentPage),
      color: AppTheme.primaryNavy,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) => _buildCard(_items[index]),
      ),
    );
  }

  Widget _buildCard(ActivityLogModel item) {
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
                    Icons.history_rounded,
                    size: 19,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.aksi,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryNavy.withValues(
                                alpha: 0.08,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              item.modul,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primaryNavy,
                              ),
                            ),
                          ),
                          Text(
                            item.actorDisplayLabel,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textDark,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _roleBadge(item.effectiveRole, item.roleLabel),
              ],
            ),
            if (item.deskripsi != null) ...[
              const SizedBox(height: 8),
              Text(
                item.deskripsi!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textDark,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 13.5,
                  color: AppTheme.textMuted,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    item.formattedCreatedAt,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                if (item.ipAddress != null)
                  Text(
                    item.ipAddress!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _roleBadge(String roleKey, String label) {
    Color bg;
    Color border;
    Color fg;
    switch (roleKey) {
      case 'admin':
        bg = AppTheme.infoBg;
        border = AppTheme.infoBorder;
        fg = AppTheme.primaryNavy;
        break;
      case 'hr':
        bg = AppTheme.warningBg;
        border = AppTheme.warningBorder;
        fg = AppTheme.warningAmber;
        break;
      case 'karyawan':
        bg = AppTheme.successBg;
        border = AppTheme.successBorder;
        fg = AppTheme.successGreen;
        break;
      default:
        bg = AppTheme.backgroundLight;
        border = AppTheme.borderLight;
        fg = AppTheme.textMuted;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: fg,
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
                fontSize: 12.5,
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
