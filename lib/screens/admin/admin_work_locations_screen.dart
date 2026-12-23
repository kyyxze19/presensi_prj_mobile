import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/user_model.dart';
import '../../models/work_location_model.dart';
import '../../services/admin/admin_work_location_service.dart';
import '../../services/location_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';
import '../../widgets/state_feedback_views.dart';
import 'work_location_form_screen.dart';

/// Halaman Kelola Lokasi Kerja & Radius Geofence khusus Admin (`/api/work-locations`).
///
/// Memuat seluruh lokasi aktif & nonaktif melalui `?include_inactive=1`.
/// Karena endpoint non-paginated dan tidak mendukung query `search`/`status_lokasi`,
/// pencarian teks (nama/alamat) & filter status dilakukan di sisi klien atas data
/// yang dimuat, tanpa menampilkan pagination palsu.
class AdminWorkLocationsScreen extends StatefulWidget {
  final UserModel user;
  final AdminWorkLocationService? service;
  final LocationService? locationService;

  const AdminWorkLocationsScreen({
    super.key,
    required this.user,
    this.service,
    this.locationService,
  });

  @override
  State<AdminWorkLocationsScreen> createState() =>
      _AdminWorkLocationsScreenState();
}

class _AdminWorkLocationsScreenState extends State<AdminWorkLocationsScreen> {
  late final AdminWorkLocationService _service;
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  List<WorkLocationModel> _allItems = const [];

  String? _statusFilter;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AdminWorkLocationService();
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

  Future<void> _loadData() async {
    if (!widget.user.isAdmin) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final res = await _service.fetchWorkLocations(includeInactive: true);
    if (!mounted) return;

    if (res.isSuccess) {
      setState(() {
        _allItems = res.items;
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = res.message;
      });
    }
  }

  List<WorkLocationModel> get _filteredItems {
    final query = _searchQuery.trim().toLowerCase();
    return _allItems.where((loc) {
      if (_statusFilter != null) {
        if (loc.statusLokasi.trim().toLowerCase() !=
            _statusFilter!.toLowerCase()) {
          return false;
        }
      }
      if (query.isNotEmpty) {
        final inName = loc.namaLokasi.toLowerCase().contains(query);
        final inAlamat = (loc.alamat ?? '').toLowerCase().contains(query);
        if (!inName && !inAlamat) return false;
      }
      return true;
    }).toList();
  }

  bool get _hasActiveFilters =>
      _statusFilter != null || _searchQuery.trim().isNotEmpty;

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _statusFilter = null;
      _searchQuery = '';
    });
  }

  Future<void> _openForm({WorkLocationModel? existing}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkLocationFormScreen(
          user: widget.user,
          existing: existing,
          service: _service,
          locationService: widget.locationService,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadData();
    }
  }

  Future<void> _confirmAndToggleStatus(WorkLocationModel item) async {
    if (_isMutating) return;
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
                  ? Icons.location_off_outlined
                  : Icons.location_on_outlined,
              color: willDeactivate
                  ? AppTheme.warningAmber
                  : AppTheme.successGreen,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                willDeactivate ? 'Nonaktifkan Lokasi?' : 'Aktifkan Lokasi?',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          willDeactivate
              ? 'Ubah status "${item.namaLokasi}" menjadi Tidak Aktif? Karyawan tidak dapat memilih lokasi nonaktif untuk presensi GPS.'
              : 'Aktifkan kembali lokasi "${item.namaLokasi}" agar dapat digunakan untuk validasi presensi GPS?',
          style: const TextStyle(
            fontSize: 13.5,
            color: AppTheme.textDark,
            height: 1.4,
          ),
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
    WorkLocationModel item,
    String targetStatus,
  ) async {
    setState(() => _isMutating = true);
    final res = await _service.updateWorkLocationStatus(
      item.idLocation,
      statusLokasi: targetStatus,
    );
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      await _loadData();
    } else {
      showAdminErrorSnackBar(context, res.message);
    }
  }

  Future<void> _confirmAndDelete(WorkLocationModel item) async {
    if (_isMutating) return;
    final confirmed = await showAdminDeleteConfirmDialog(
      context: context,
      entityLabel: 'Lokasi Kerja',
      itemName: item.namaLokasi,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    final res = await _service.deleteWorkLocation(item.idLocation);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      await _loadData();
      return;
    }

    if (AdminWorkLocationService.isRelationDeleteConstraint(res)) {
      final shouldDeactivate = await showAdminDeleteBlockedDialog(
        context: context,
        entityLabel: 'Lokasi Kerja',
        itemName: item.namaLokasi,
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

  Future<void> _showDetail(WorkLocationModel item) async {
    WorkLocationModel detail = item;
    final res = await _service.fetchWorkLocationDetail(item.idLocation);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      detail = res.data!;
    } else if (res.isNotFound || res.isForbidden) {
      showAdminErrorSnackBar(context, res.message);
      return;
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
                          detail.namaLokasi,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ID Lokasi #${detail.idLocation}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdminStatusBadge(status: detail.statusLokasi),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _detailRow('Nama Lokasi', detail.namaLokasi),
              _detailRow('Alamat', detail.alamat ?? '-'),
              _detailRow('Latitude', detail.latitude.toStringAsFixed(6)),
              _detailRow('Longitude', detail.longitude.toStringAsFixed(6)),
              _detailRow('Radius Geofence', '${detail.radiusMeter} meter'),
              _detailRow('Status Lokasi', detail.statusLokasi),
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
                      label: const Text('Edit'),
                    ),
                  ),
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
                            ? Icons.location_off_outlined
                            : Icons.location_on_outlined,
                        size: 17,
                      ),
                      label: Text(detail.isActive ? 'Nonaktifkan' : 'Aktifkan'),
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

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredItems;

    return AdminGuardScaffold(
      user: widget.user,
      title: 'Kelola Lokasi Kerja',
      subtitle: 'Master Lokasi & Geofence GPS • Administrator',
      actions: [
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _isLoading ? null : _loadData,
        ),
      ],
      primaryActionLabel: 'Tambah Lokasi',
      primaryActionIcon: Icons.add_location_alt_outlined,
      onPrimaryAction: _isMutating ? null : () => _openForm(),
      body: Column(
        children: [
          _buildClientFilterBar(filtered.length),
          if (_isMutating)
            const LinearProgressIndicator(color: AppTheme.primaryNavy),
          Expanded(child: _buildListBody(filtered)),
        ],
      ),
    );
  }

  Widget _buildClientFilterBar(int visibleCount) {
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
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Cari nama lokasi atau alamat...',
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded, size: 19),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Bersihkan pencarian',
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => _searchQuery = value),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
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
          if (!_isLoading && _errorMessage == null) ...[
            const SizedBox(height: 4),
            Text(
              'Menampilkan $visibleCount dari ${_allItems.length} lokasi kerja',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusChip(String label, String? value) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: _statusFilter == value,
      onSelected: (_) => setState(() => _statusFilter = value),
    );
  }

  Widget _buildListBody(List<WorkLocationModel> filtered) {
    if (_isLoading) {
      return const AppLoadingView(message: 'Memuat daftar lokasi kerja...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Lokasi Kerja',
        message: _errorMessage!,
        onRetry: _loadData,
      );
    }

    if (_allItems.isEmpty) {
      return AppEmptyView(
        icon: Icons.location_off_outlined,
        title: 'Belum Ada Lokasi Kerja',
        subtitle: 'Tambahkan koordinat kantor dan radius geofence untuk presensi GPS.',
        actionLabel: 'Tambah Lokasi',
        onAction: () => _openForm(),
      );
    }

    if (filtered.isEmpty) {
      return AppEmptyView(
        icon: Icons.search_off_rounded,
        title: 'Lokasi Tidak Ditemukan',
        subtitle: 'Tidak ada lokasi kerja yang cocok dengan pencarian atau filter status.',
        actionLabel: 'Reset Filter',
        onAction: _resetFilters,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppTheme.primaryNavy,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        itemCount: filtered.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) => _buildCard(filtered[index]),
      ),
    );
  }

  Widget _buildCard(WorkLocationModel item) {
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
                    Icons.location_on_outlined,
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
                        item.namaLokasi,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (item.alamat != null && item.alamat!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.alamat!,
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
                AdminStatusBadge(status: item.statusLokasi),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _tag(Icons.my_location_rounded, item.formattedCoordinates),
                _tag(Icons.radar_rounded, 'Radius ${item.radiusMeter} m'),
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
                  onPressed: _isMutating
                      ? null
                      : () => _confirmAndToggleStatus(item),
                  icon: Icon(
                    item.isActive
                        ? Icons.location_off_outlined
                        : Icons.location_on_outlined,
                    size: 16,
                  ),
                  label: Text(item.isActive ? 'Nonaktifkan' : 'Aktifkan'),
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

  Widget _tag(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.backgroundLight,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppTheme.textMuted),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(fontSize: 11.5, color: AppTheme.textDark),
          ),
        ],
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
