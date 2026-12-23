import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/position_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_organization_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';
import '../../widgets/admin/admin_pagination_bar.dart';
import '../../widgets/state_feedback_views.dart';
import 'position_form_screen.dart';

/// Halaman Kelola Jabatan khusus Admin (CRUD + Filter + Pagination).
class AdminPositionsScreen extends StatefulWidget {
  final UserModel user;
  final AdminOrganizationService? service;

  const AdminPositionsScreen({super.key, required this.user, this.service});

  @override
  State<AdminPositionsScreen> createState() => _AdminPositionsScreenState();
}

class _AdminPositionsScreenState extends State<AdminPositionsScreen> {
  late final AdminOrganizationService _service;

  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  List<PositionModel> _items = const [];
  PaginatedMeta? _meta;

  String? _statusFilter;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AdminOrganizationService();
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

    final res = await _service.fetchPositions(
      statusJabatan: _statusFilter,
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

  Future<void> _openForm({PositionModel? existing}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PositionFormScreen(
          user: widget.user,
          existing: existing,
          service: _service,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadData(page: existing == null ? 1 : _currentPage);
    }
  }

  Future<void> _showDetail(PositionModel item) async {
    PositionModel detail = item;
    final res = await _service.fetchPositionDetail(item.idPosition);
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
                          detail.namaJabatan,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detail.kodeJabatan ?? 'ID #${detail.idPosition}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdminStatusBadge(status: detail.statusJabatan),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _detailRow('Kode Jabatan', detail.kodeJabatan ?? '-'),
              _detailRow('Nama Jabatan', detail.namaJabatan),
              _detailRow('Level Jabatan', detail.levelJabatan ?? '-'),
              _detailRow(
                'Jumlah Karyawan',
                '${detail.employeesCount ?? 0} karyawan',
              ),
              _detailRow('Status', detail.statusJabatan),
              _detailRow('Deskripsi', detail.deskripsi ?? '-'),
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

  Future<void> _confirmAndDelete(PositionModel item) async {
    if (_isMutating) return;
    final confirmed = await showAdminDeleteConfirmDialog(
      context: context,
      entityLabel: 'Jabatan',
      itemName: item.namaJabatan,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    final res = await _service.deletePosition(item.idPosition);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      await _loadData(page: _currentPage);
      return;
    }

    if (res.isValidationError) {
      final shouldDeactivate = await showAdminDeleteBlockedDialog(
        context: context,
        entityLabel: 'Jabatan',
        itemName: item.namaJabatan,
        backendMessage: res.message,
        showDeactivateOption: item.isActive,
      );
      if (shouldDeactivate && mounted) {
        await _deactivatePosition(item);
      }
      return;
    }

    showAdminErrorSnackBar(context, res.message);
  }

  Future<void> _deactivatePosition(PositionModel item) async {
    setState(() => _isMutating = true);
    final res = await _service.updatePosition(
      item.idPosition,
      statusJabatan: 'Tidak Aktif',
    );
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(
        context,
        'Jabatan "${item.namaJabatan}" berhasil dinonaktifkan.',
      );
      await _loadData(page: _currentPage);
    } else {
      showAdminErrorSnackBar(context, res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminGuardScaffold(
      user: widget.user,
      title: 'Kelola Jabatan',
      subtitle: 'Master Data Organisasi • Administrator',
      actions: [
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _isLoading ? null : () => _loadData(page: _currentPage),
        ),
      ],
      primaryActionLabel: 'Tambah Jabatan',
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceWhite,
        border: Border(bottom: BorderSide(color: AppTheme.borderLight)),
      ),
      child: Wrap(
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
          _filterChip('Semua', null),
          _filterChip('Aktif', 'Aktif'),
          _filterChip('Tidak Aktif', 'Tidak Aktif'),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String? value) {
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
      return const AppLoadingView(message: 'Memuat daftar jabatan...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Jabatan',
        message: _errorMessage!,
        onRetry: () => _loadData(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return AppEmptyView(
        icon: Icons.work_outline_rounded,
        title: 'Belum Ada Data Jabatan',
        subtitle: _statusFilter != null
            ? 'Tidak ditemukan jabatan dengan status "$_statusFilter".'
            : 'Tambahkan jabatan perusahaan untuk melengkapi data karyawan.',
        actionLabel: 'Tambah Jabatan',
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

  Widget _buildCard(PositionModel item) {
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
                    Icons.work_outline_rounded,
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
                        item.namaJabatan,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.levelJabatan != null
                            ? '${item.kodeJabatan ?? "ID #${item.idPosition}"} • ${item.levelJabatan}'
                            : (item.kodeJabatan ?? 'ID #${item.idPosition}'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                AdminStatusBadge(status: item.statusJabatan),
              ],
            ),
            if (item.deskripsi != null && item.deskripsi!.isNotEmpty) ...[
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
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.people_outline_rounded,
                  size: 15,
                  color: AppTheme.textMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  '${item.employeesCount ?? 0} karyawan',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMuted,
                  ),
                ),
                const Spacer(),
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
