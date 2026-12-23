import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/department_model.dart';
import '../../models/employee_model.dart';
import '../../models/position_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_employee_service.dart';
import '../../services/admin/admin_organization_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';
import '../../widgets/admin/admin_pagination_bar.dart';
import '../../widgets/state_feedback_views.dart';
import 'employee_form_screen.dart';

/// Halaman Kelola Data Karyawan khusus Admin (CRUD + Search + Filter + Pagination).
class AdminEmployeesScreen extends StatefulWidget {
  final UserModel user;
  final AdminEmployeeService? employeeService;
  final AdminOrganizationService? organizationService;

  const AdminEmployeesScreen({
    super.key,
    required this.user,
    this.employeeService,
    this.organizationService,
  });

  @override
  State<AdminEmployeesScreen> createState() => _AdminEmployeesScreenState();
}

class _AdminEmployeesScreenState extends State<AdminEmployeesScreen> {
  late final AdminEmployeeService _employeeService;
  late final AdminOrganizationService _organizationService;
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  List<EmployeeModel> _items = const [];
  PaginatedMeta? _meta;

  List<DepartmentModel> _departments = const [];
  List<PositionModel> _positions = const [];

  int? _departmentFilter;
  int? _positionFilter;
  String? _statusFilter;
  String _appliedSearch = '';
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _employeeService = widget.employeeService ?? AdminEmployeeService();
    _organizationService =
        widget.organizationService ?? AdminOrganizationService();

    if (widget.user.isAdmin) {
      _loadFilterOptions();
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

  Future<void> _loadFilterOptions() async {
    final deptRes = await _organizationService.fetchDepartments(perPage: 100);
    final posRes = await _organizationService.fetchPositions(perPage: 100);
    if (!mounted) return;
    setState(() {
      if (deptRes.isSuccess) _departments = deptRes.items;
      if (posRes.isSuccess) _positions = posRes.items;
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

    final res = await _employeeService.fetchEmployees(
      idDepartment: _departmentFilter,
      idPosition: _positionFilter,
      statusKaryawan: _statusFilter,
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
      _departmentFilter = null;
      _positionFilter = null;
      _statusFilter = null;
    });
    _loadData(page: 1);
  }

  bool get _hasActiveFilters =>
      _appliedSearch.isNotEmpty ||
      _departmentFilter != null ||
      _positionFilter != null ||
      _statusFilter != null;

  Future<void> _openForm({EmployeeModel? existing}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EmployeeFormScreen(
          user: widget.user,
          existing: existing,
          employeeService: _employeeService,
          organizationService: _organizationService,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadData(page: existing == null ? 1 : _currentPage);
    }
  }

  Future<void> _showDetail(EmployeeModel item) async {
    EmployeeModel detail = item;
    final res = await _employeeService.fetchEmployeeDetail(item.idEmployee);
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
                          detail.namaKaryawan,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detail.employeeCode ?? 'ID #${detail.idEmployee}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdminStatusBadge(status: detail.statusKaryawan ?? 'Aktif'),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              _detailRow('Kode Karyawan', detail.employeeCode ?? '-'),
              _detailRow('Nama Karyawan', detail.namaKaryawan),
              _detailRow('Jenis Kelamin', detail.jenisKelaminLabel),
              _detailRow('Departemen', detail.departmentName ?? '-'),
              _detailRow('Unit Kerja', detail.unitKerja ?? '-'),
              _detailRow('Jabatan', detail.positionName ?? '-'),
              _detailRow('Tanggal Masuk', detail.tanggalMasuk ?? '-'),
              _detailRow('No. Telepon', detail.noTelepon ?? '-'),
              _detailRow('Alamat', detail.alamat ?? '-'),
              const SizedBox(height: 10),
              const Divider(color: AppTheme.borderLight),
              const SizedBox(height: 6),
              const Text(
                'Akun Pengguna Tertaut',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 6),
              if (detail.linkedUser != null) ...[
                _detailRow('Username', detail.linkedUser!.username),
                _detailRow('Role', detail.linkedUser!.role.toUpperCase()),
                _detailRow('Status Akun', detail.linkedUser!.statusUser),
              ] else
                const Text(
                  'Belum ditautkan dengan akun pengguna.',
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

  Future<void> _confirmAndDelete(EmployeeModel item) async {
    if (_isMutating) return;
    final confirmed = await showAdminDeleteConfirmDialog(
      context: context,
      entityLabel: 'Karyawan',
      itemName: item.displayLabel,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    final res = await _employeeService.deleteEmployee(item.idEmployee);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      await _loadData(page: _currentPage);
      return;
    }

    // Periksa pesan backend sebelum menawarkan penonaktifan (tidak mengasumsikan
    // semua HTTP 422 adalah kendala relasi).
    if (AdminEmployeeService.isRelationDeleteConstraint(res)) {
      final shouldDeactivate = await showAdminDeleteBlockedDialog(
        context: context,
        entityLabel: 'Karyawan',
        itemName: item.displayLabel,
        backendMessage: res.message,
        showDeactivateOption: item.isActive,
      );
      if (shouldDeactivate && mounted) {
        await _deactivateEmployee(item);
      }
      return;
    }

    showAdminErrorSnackBar(context, res.message);
  }

  Future<void> _deactivateEmployee(EmployeeModel item) async {
    setState(() => _isMutating = true);
    final res = await _employeeService.updateEmployee(
      item.idEmployee,
      statusKaryawan: 'Tidak Aktif',
    );
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(
        context,
        'Karyawan "${item.namaKaryawan}" berhasil dinonaktifkan.',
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
      title: 'Kelola Data Karyawan',
      subtitle: 'Master Data Karyawan • Administrator',
      actions: [
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _isLoading ? null : () => _loadData(page: _currentPage),
        ),
      ],
      primaryActionLabel: 'Tambah Karyawan',
      primaryActionIcon: Icons.person_add_alt_1_rounded,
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
                    hintText: 'Cari nama atau kode karyawan...',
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
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int?>(
                  initialValue: _departmentFilter,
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
                    setState(() => _departmentFilter = v);
                    _loadData(page: 1);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  initialValue: _positionFilter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Jabatan',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Semua Jabatan'),
                    ),
                    ..._positions.map(
                      (p) => DropdownMenuItem<int?>(
                        value: p.idPosition,
                        child: Text(
                          p.namaJabatan,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _positionFilter = v);
                    _loadData(page: 1);
                  },
                ),
              ),
            ],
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
        ],
      ),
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
      return const AppLoadingView(message: 'Memuat daftar karyawan...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Karyawan',
        message: _errorMessage!,
        onRetry: () => _loadData(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return AppEmptyView(
        icon: Icons.badge_outlined,
        title: 'Belum Ada Data Karyawan',
        subtitle: _hasActiveFilters
            ? 'Tidak ditemukan karyawan yang sesuai filter/pencarian.'
            : 'Tambahkan data karyawan PT Prima Rama Jaya.',
        actionLabel: _hasActiveFilters ? 'Reset Filter' : 'Tambah Karyawan',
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

  Widget _buildCard(EmployeeModel item) {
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
                    Icons.badge_outlined,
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
                        item.namaKaryawan,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.employeeCode ?? 'ID #${item.idEmployee}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                AdminStatusBadge(status: item.statusKaryawan ?? 'Aktif'),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _infoChip(
                  Icons.apartment_outlined,
                  item.departmentName ?? 'Tanpa Departemen',
                ),
                _infoChip(
                  Icons.work_outline_rounded,
                  item.positionName ?? 'Tanpa Jabatan',
                ),
              ],
            ),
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

  Widget _infoChip(IconData icon, String label) {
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
            label,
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
