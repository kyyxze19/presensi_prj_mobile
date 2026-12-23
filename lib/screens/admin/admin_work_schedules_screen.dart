import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/user_model.dart';
import '../../models/work_schedule_model.dart';
import '../../services/admin/admin_schedule_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';
import '../../widgets/admin/admin_pagination_bar.dart';
import '../../widgets/state_feedback_views.dart';
import 'work_schedule_form_screen.dart';

/// Halaman Kelola Jadwal Kerja khusus Admin (CRUD + Filter + Pagination).
class AdminWorkSchedulesScreen extends StatefulWidget {
  final UserModel user;
  final AdminScheduleService? service;

  const AdminWorkSchedulesScreen({super.key, required this.user, this.service});

  @override
  State<AdminWorkSchedulesScreen> createState() =>
      _AdminWorkSchedulesScreenState();
}

class _AdminWorkSchedulesScreenState extends State<AdminWorkSchedulesScreen> {
  late final AdminScheduleService _service;

  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  List<WorkScheduleModel> _items = const [];
  PaginatedMeta? _meta;

  String? _typeFilter;
  String? _statusFilter;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AdminScheduleService();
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

    final res = await _service.fetchWorkSchedules(
      tipeJadwal: _typeFilter,
      statusJadwal: _statusFilter,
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

  Future<void> _openForm({WorkScheduleModel? existing}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkScheduleFormScreen(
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

  Future<void> _showDetail(WorkScheduleModel item) async {
    WorkScheduleModel detail = item;
    final res = await _service.fetchWorkScheduleDetail(item.idSchedule);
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
                          detail.namaJadwal,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tipe: ${detail.tipeJadwalLabel} • ID #${detail.idSchedule}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdminStatusBadge(status: detail.statusJadwal),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _detailRow('Jam Masuk', detail.jamMasuk ?? '-'),
              _detailRow('Jam Pulang', detail.jamPulang ?? '-'),
              _detailRow('Toleransi', '${detail.toleransiMenit ?? 0} menit'),
              _detailRow(
                'Hari Kerja',
                detail.hariKerja.isNotEmpty ? detail.hariKerja.join(', ') : '-',
              ),
              _detailRow(
                'Libur Mingguan',
                detail.weeklyOffDays.isNotEmpty
                    ? detail.weeklyOffDays.join(', ')
                    : '-',
              ),
              _detailRow('Status', detail.statusJadwal),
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

  Future<void> _confirmAndDelete(WorkScheduleModel item) async {
    if (_isMutating) return;
    final confirmed = await showAdminDeleteConfirmDialog(
      context: context,
      entityLabel: 'Jadwal Kerja',
      itemName: item.namaJadwal,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    final res = await _service.deleteWorkSchedule(item.idSchedule);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      await _loadData(page: _currentPage);
      return;
    }

    if (AdminScheduleService.isScheduleDeleteConstraint(res)) {
      final shouldDeactivate = await showAdminDeleteBlockedDialog(
        context: context,
        entityLabel: 'Jadwal Kerja',
        itemName: item.namaJadwal,
        backendMessage: res.message,
        showDeactivateOption: item.isActive,
      );
      if (shouldDeactivate && mounted) {
        await _deactivateSchedule(item);
      }
      return;
    }

    showAdminErrorSnackBar(context, res.message);
  }

  Future<void> _deactivateSchedule(WorkScheduleModel item) async {
    setState(() => _isMutating = true);
    final res = await _service.updateWorkSchedule(
      item.idSchedule,
      statusJadwal: 'Tidak Aktif',
    );
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(
        context,
        'Jadwal kerja "${item.namaJadwal}" berhasil dinonaktifkan.',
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
      title: 'Kelola Jadwal Kerja',
      subtitle: 'Master Operasional • Administrator',
      actions: [
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _isLoading ? null : () => _loadData(page: _currentPage),
        ),
      ],
      primaryActionLabel: 'Tambah Jadwal',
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
              _typeChip('Semua', null),
              _typeChip('Reguler', 'reguler'),
              _typeChip('Shift', 'shift'),
            ],
          ),
          const SizedBox(height: 6),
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
            ],
          ),
        ],
      ),
    );
  }

  Widget _typeChip(String label, String? value) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: _typeFilter == value,
      onSelected: (_) {
        if (_typeFilter == value) return;
        setState(() => _typeFilter = value);
        _loadData(page: 1);
      },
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
      return const AppLoadingView(message: 'Memuat daftar jadwal kerja...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Jadwal Kerja',
        message: _errorMessage!,
        onRetry: () => _loadData(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return AppEmptyView(
        icon: Icons.schedule_rounded,
        title: 'Belum Ada Jadwal Kerja',
        subtitle: (_typeFilter != null || _statusFilter != null)
            ? 'Tidak ditemukan jadwal kerja dengan filter yang dipilih.'
            : 'Tambahkan jadwal kerja reguler atau shift perusahaan.',
        actionLabel: 'Tambah Jadwal',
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

  Widget _buildCard(WorkScheduleModel item) {
    final isShift = item.tipeJadwal.trim().toLowerCase() == 'shift';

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
                    isShift
                        ? Icons.nights_stay_outlined
                        : Icons.schedule_rounded,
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
                        item.namaJadwal,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isShift
                                  ? AppTheme.accentGold.withValues(alpha: 0.16)
                                  : AppTheme.primaryNavy.withValues(
                                      alpha: 0.08,
                                    ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              item.tipeJadwalLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isShift
                                    ? AppTheme.warningAmber
                                    : AppTheme.primaryNavy,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.formattedJamKerja,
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
                AdminStatusBadge(status: item.statusJadwal),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.timer_outlined,
                  size: 14,
                  color: AppTheme.textMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  'Toleransi: ${item.toleransiMenit ?? 0} menit',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
            if (item.hariKerja.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.calendar_today_outlined,
                      size: 13.5,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      item.hariKerja.join(', '),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textDark,
                      ),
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
