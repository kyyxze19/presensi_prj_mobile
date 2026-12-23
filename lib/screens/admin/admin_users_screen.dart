import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/admin_user_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_employee_service.dart';
import '../../services/admin/admin_user_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';
import '../../widgets/admin/admin_pagination_bar.dart';
import '../../widgets/state_feedback_views.dart';
import 'user_form_screen.dart';

/// Halaman Kelola Akun Pengguna & Role khusus Admin (`/api/users`).
class AdminUsersScreen extends StatefulWidget {
  final UserModel user;
  final AdminUserService? userService;
  final AdminEmployeeService? employeeService;

  const AdminUsersScreen({
    super.key,
    required this.user,
    this.userService,
    this.employeeService,
  });

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  late final AdminUserService _userService;
  late final AdminEmployeeService _employeeService;
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  List<AdminUserModel> _items = const [];
  PaginatedMeta? _meta;

  String? _roleFilter;
  String? _statusFilter;
  String _appliedSearch = '';
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _userService = widget.userService ?? AdminUserService();
    _employeeService = widget.employeeService ?? AdminEmployeeService();
    if (widget.user.isAdmin) {
      _loadData();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData({int? page}) async {
    if (!widget.user.isAdmin) return;
    final targetPage = page ?? _currentPage;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = targetPage;
    });

    final res = await _userService.fetchUsers(
      role: _roleFilter,
      statusUser: _statusFilter,
      search: _appliedSearch.isEmpty ? null : _appliedSearch,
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

  bool get _hasActiveFilters =>
      _appliedSearch.isNotEmpty || _roleFilter != null || _statusFilter != null;

  void _applySearch() {
    final query = _searchController.text.trim();
    if (query == _appliedSearch) return;
    setState(() => _appliedSearch = query);
    _loadData(page: 1);
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _appliedSearch = '';
      _roleFilter = null;
      _statusFilter = null;
    });
    _loadData(page: 1);
  }

  bool _isSelf(AdminUserModel item) => item.idUser == widget.user.idUser;

  Future<void> _openForm({AdminUserModel? existing}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => UserFormScreen(
          user: widget.user,
          existing: existing,
          userService: _userService,
          employeeService: _employeeService,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadData(page: existing == null ? 1 : _currentPage);
    }
  }

  Future<void> _confirmAndToggleStatus(AdminUserModel item) async {
    if (_isMutating) return;
    if (_isSelf(item) && item.isActive) {
      showAdminErrorSnackBar(
        context,
        'Anda tidak dapat menonaktifkan akun Anda sendiri.',
      );
      return;
    }

    final targetStatus = item.isActive ? 'Tidak Aktif' : 'Aktif';
    final willDeactivate = targetStatus == 'Tidak Aktif';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              willDeactivate
                  ? Icons.block_rounded
                  : Icons.check_circle_outline_rounded,
              color: willDeactivate
                  ? AppTheme.warningAmber
                  : AppTheme.successGreen,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                willDeactivate ? 'Nonaktifkan Akun?' : 'Aktifkan Akun?',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ubah status akun "${item.username}" menjadi $targetStatus?',
              style: const TextStyle(fontSize: 13.5, color: AppTheme.textDark),
            ),
            if (willDeactivate) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: const Text(
                  'Perhatian: Menonaktifkan akun akan otomatis menghapus seluruh token login (Sanctum) pengguna tersebut sehingga sesi aktif langsung berakhir.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.warningAmber,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: willDeactivate
                  ? AppTheme.warningAmber
                  : AppTheme.successGreen,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(willDeactivate ? 'Nonaktifkan' : 'Aktifkan'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await _executeUpdateStatus(item, targetStatus);
  }

  Future<void> _executeUpdateStatus(
    AdminUserModel item,
    String targetStatus,
  ) async {
    setState(() => _isMutating = true);
    final res = await _userService.updateUserStatus(
      item.idUser,
      statusUser: targetStatus,
    );
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      await _loadData(page: _currentPage);
    } else {
      showAdminErrorSnackBar(context, res.message);
    }
  }

  Future<void> _confirmAndDelete(AdminUserModel item) async {
    if (_isMutating) return;
    if (_isSelf(item)) {
      showAdminErrorSnackBar(
        context,
        'Anda tidak dapat menghapus akun Anda sendiri.',
      );
      return;
    }

    final confirmed = await showAdminDeleteConfirmDialog(
      context: context,
      entityLabel: 'Akun Pengguna',
      itemName: item.username,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    final res = await _userService.deleteUser(item.idUser);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      await _loadData(page: _currentPage);
      return;
    }

    if (AdminUserService.isRelationDeleteConstraint(res)) {
      final shouldDeactivate = await showAdminDeleteBlockedDialog(
        context: context,
        entityLabel: 'Akun Pengguna',
        itemName: item.username,
        backendMessage: res.message,
        showDeactivateOption: item.isActive,
      );
      if (shouldDeactivate && mounted) {
        await _executeUpdateStatus(item, 'Tidak Aktif');
      }
      return;
    }

    showAdminErrorSnackBar(context, res.message);
  }

  Future<void> _showDetail(AdminUserModel item) async {
    AdminUserModel detail = item;
    final res = await _userService.fetchUserDetail(item.idUser);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      detail = res.data!;
    } else if (res.isNotFound || res.isForbidden) {
      showAdminErrorSnackBar(context, res.message);
      return;
    }

    final isSelf = _isSelf(detail);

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
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                detail.username,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryNavy,
                                ),
                              ),
                            ),
                            if (isSelf) ...[
                              const SizedBox(width: 6),
                              _selfTag(),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ID #${detail.idUser} • Role ${detail.roleLabel}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdminStatusBadge(status: detail.statusUser),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _detailRow('Username', detail.username),
              _detailRow('Role', detail.roleLabel),
              _detailRow('Status Akun', detail.statusUser),
              const SizedBox(height: 10),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              const Text(
                'Relasi Data Karyawan',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 6),
              if (detail.employee != null) ...[
                _detailRow(
                  'Kode Karyawan',
                  detail.employee!.employeeCode ?? '-',
                ),
                _detailRow('Nama Karyawan', detail.employee!.namaKaryawan),
                _detailRow('Departemen', detail.departmentName ?? '-'),
                _detailRow('Jabatan', detail.positionName ?? '-'),
              ] else if (detail.idEmployee != null) ...[
                _detailRow('ID Karyawan', '#${detail.idEmployee}'),
              ] else
                const Text(
                  'Tidak ditautkan dengan data karyawan.',
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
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
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Edit / Reset PW'),
                    ),
                  ),
                  if (!isSelf) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: detail.isActive
                              ? AppTheme.warningAmber
                              : AppTheme.successGreen,
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _confirmAndToggleStatus(detail);
                        },
                        icon: Icon(
                          detail.isActive
                              ? Icons.block_rounded
                              : Icons.check_circle_outline_rounded,
                          size: 17,
                        ),
                        label: Text(
                          detail.isActive ? 'Nonaktifkan' : 'Aktifkan',
                        ),
                      ),
                    ),
                  ],
                ],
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
      title: 'Kelola Akun Pengguna',
      subtitle: 'Manajemen User & Role • Administrator',
      actions: [
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _isLoading ? null : () => _loadData(page: _currentPage),
        ),
      ],
      primaryActionLabel: 'Tambah Akun',
      primaryActionIcon: Icons.person_add_outlined,
      onPrimaryAction: _isMutating ? null : () => _openForm(),
      body: Column(
        children: [
          _buildSearchAndFilters(),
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

  Widget _buildSearchAndFilters() {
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
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _applySearch(),
                  decoration: InputDecoration(
                    hintText: 'Cari username...',
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    suffixIcon:
                        _searchController.text.isNotEmpty ||
                            _appliedSearch.isNotEmpty
                        ? IconButton(
                            tooltip: 'Bersihkan pencarian',
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              if (_appliedSearch.isNotEmpty) {
                                setState(() => _appliedSearch = '');
                                _loadData(page: 1);
                              } else {
                                setState(() {});
                              }
                            },
                          )
                        : null,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
                onPressed: _applySearch,
                child: const Text('Cari'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Text(
                  'Role:',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(width: 6),
                _roleChip('Semua', null),
                const SizedBox(width: 6),
                _roleChip('Admin', 'admin'),
                const SizedBox(width: 6),
                _roleChip('HR', 'hr'),
                const SizedBox(width: 6),
                _roleChip('Karyawan', 'karyawan'),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Status:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textMuted,
                ),
              ),
              _statusChip('Semua', null),
              _statusChip('Aktif', 'Aktif'),
              _statusChip('Tidak Aktif', 'Tidak Aktif'),
              if (_hasActiveFilters)
                TextButton(
                  onPressed: _resetFilters,
                  child: const Text('Reset', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _roleChip(String label, String? value) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: _roleFilter == value,
      onSelected: (_) {
        if (_roleFilter == value) return;
        setState(() => _roleFilter = value);
        _loadData(page: 1);
      },
    );
  }

  Widget _statusChip(String label, String? value) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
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
      return const AppLoadingView(message: 'Memuat daftar akun pengguna...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Akun Pengguna',
        message: _errorMessage!,
        onRetry: () => _loadData(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return AppEmptyView(
        icon: Icons.manage_accounts_outlined,
        title: 'Belum Ada Akun Pengguna',
        subtitle: _hasActiveFilters
            ? 'Tidak ditemukan akun yang sesuai filter/pencarian.'
            : 'Tambahkan akun Admin, HR, atau Karyawan.',
        actionLabel: _hasActiveFilters ? 'Reset Filter' : 'Tambah Akun',
        onAction: _hasActiveFilters ? _resetFilters : () => _openForm(),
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

  Widget _buildCard(AdminUserModel item) {
    final isSelf = _isSelf(item);

    return InkWell(
      onTap: () => _showDetail(item),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelf ? AppTheme.accentGold : AppTheme.borderLight,
          ),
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
                    Icons.manage_accounts_outlined,
                    size: 20,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            item.username,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          _roleBadge(item),
                          if (isSelf) _selfTag(),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.employeeDisplayLabel != null
                            ? 'Karyawan: ${item.employeeDisplayLabel}'
                            : (item.idEmployee != null
                                  ? 'Karyawan #${item.idEmployee}'
                                  : 'Tidak tertaut data karyawan'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                AdminStatusBadge(status: item.statusUser),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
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
                    foregroundColor: item.isActive
                        ? AppTheme.warningAmber
                        : AppTheme.successGreen,
                  ),
                  onPressed: (_isMutating || isSelf)
                      ? null
                      : () => _confirmAndToggleStatus(item),
                  icon: Icon(
                    item.isActive
                        ? Icons.block_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 16,
                  ),
                  label: Text(item.isActive ? 'Nonaktifkan' : 'Aktifkan'),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.errorRed,
                  ),
                  onPressed: (_isMutating || isSelf)
                      ? null
                      : () => _confirmAndDelete(item),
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

  Widget _roleBadge(AdminUserModel item) {
    Color bg;
    Color fg;
    switch (item.role) {
      case 'admin':
        bg = AppTheme.primaryNavy.withValues(alpha: 0.1);
        fg = AppTheme.primaryNavy;
        break;
      case 'hr':
        bg = AppTheme.infoBg;
        fg = AppTheme.infoBlue;
        break;
      default:
        bg = AppTheme.backgroundLight;
        fg = AppTheme.textDark;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        item.roleLabel,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }

  Widget _selfTag() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.goldLight,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppTheme.accentGold),
      ),
      child: const Text(
        'Akun Anda',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: AppTheme.primaryNavy,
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
