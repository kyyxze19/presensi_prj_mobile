import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/leave_request_model.dart';
import '../../models/user_model.dart';
import '../../services/leave_request_service.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/state_feedback_views.dart';
import 'leave_request_form_screen.dart';

/// Halaman Riwayat & Pengajuan Izin / Sakit khusus Karyawan.
///
/// KETENTUAN RBAC:
/// - Menampilkan hanya pengajuan milik karyawan yang sedang login (`GET /api/leave-requests`).
/// - Tombol `Ajukan Izin / Sakit` membuka `LeaveRequestFormScreen` (`POST /api/leave-requests`).
/// - TIDAK menyediakan tombol persetujuan atau penolakan (kewenangan penuh HR).
class LeaveRequestsScreen extends StatefulWidget {
  final UserModel user;
  final LeaveRequestService? leaveRequestService;
  final AttachmentPickerCallback? onPickAttachment;

  const LeaveRequestsScreen({
    super.key,
    required this.user,
    this.leaveRequestService,
    this.onPickAttachment,
  });

  @override
  State<LeaveRequestsScreen> createState() => _LeaveRequestsScreenState();
}

class _LeaveRequestsScreenState extends State<LeaveRequestsScreen> {
  static const List<String> _jenisOptions = ['Semua', 'Izin', 'Sakit'];
  static const List<String> _statusOptions = [
    'Semua',
    'Menunggu',
    'Disetujui',
    'Ditolak',
  ];

  late final LeaveRequestService _service;
  String _selectedJenis = 'Semua';
  String _selectedStatus = 'Semua';

  bool _isLoading = true;
  String? _errorMessage;
  List<LeaveRequestModel> _items = const [];
  PaginatedMeta? _meta;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _service = widget.leaveRequestService ?? LeaveRequestService();
    _loadRequests(page: 1);
  }

  Future<void> _loadRequests({int? page}) async {
    final targetPage = page ?? _currentPage;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _service.fetchLeaveRequests(
      jenisPengajuan: _selectedJenis == 'Semua' ? null : _selectedJenis,
      statusPengajuan: _selectedStatus == 'Semua' ? null : _selectedStatus,
      page: targetPage,
    );

    if (!mounted) return;

    if (!result.isSuccess) {
      setState(() {
        _isLoading = false;
        _errorMessage = result.message;
      });
      return;
    }

    // Pastikan hanya menampilkan pengajuan milik karyawan yang sedang login
    final ownEmployeeId = widget.user.idEmployee;
    final filtered = ownEmployeeId != null
        ? result.items
              .where(
                (item) =>
                    item.idEmployee == 0 || item.idEmployee == ownEmployeeId,
              )
              .toList()
        : result.items;

    setState(() {
      _isLoading = false;
      _errorMessage = null;
      _items = filtered;
      _meta = result.meta;
      _currentPage = result.meta?.currentPage ?? targetPage;
    });
  }

  Future<void> _openCreateForm() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LeaveRequestFormScreen(
          user: widget.user,
          leaveRequestService: _service,
          onPickAttachment: widget.onPickAttachment,
        ),
      ),
    );
    if (created == true && mounted) {
      _loadRequests(page: 1);
    }
  }

  Future<void> _openDetailSheet(LeaveRequestModel item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          _LeaveRequestDetailSheet(initialItem: item, service: _service),
    );
    if (mounted) {
      _loadRequests(page: _currentPage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Pengajuan Izin & Sakit',
        subtitle: 'Riwayat dan pengajuan pribadi',
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadRequests(page: _currentPage),
          ),
        ],
      ),
      floatingActionButton: widget.user.isKaryawan
          ? FloatingActionButton.extended(
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: AppTheme.surfaceWhite,
              onPressed: _openCreateForm,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Ajukan Baru'),
            )
          : null,
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(child: _buildBody()),
        ],
      ),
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Text(
                  'Jenis:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(width: 8),
                ..._jenisOptions.map((jenis) {
                  final selected = _selectedJenis == jenis;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(jenis),
                      selected: selected,
                      selectedColor: AppTheme.goldLight,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected
                            ? AppTheme.primaryNavy
                            : AppTheme.textMuted,
                      ),
                      onSelected: (isSel) {
                        if (!isSel || _selectedJenis == jenis) return;
                        setState(() => _selectedJenis = jenis);
                        _loadRequests(page: 1);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 6),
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
                const SizedBox(width: 8),
                ..._statusOptions.map((status) {
                  final selected = _selectedStatus == status;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(status),
                      selected: selected,
                      selectedColor: AppTheme.goldLight,
                      labelStyle: TextStyle(
                        fontSize: 12,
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
                        _loadRequests(page: 1);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const AppLoadingView(message: 'Memuat riwayat pengajuan...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Pengajuan',
        message: _errorMessage!,
        onRetry: () => _loadRequests(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadRequests(page: 1),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            AppEmptyView(
              icon: Icons.medical_services_outlined,
              title: 'Belum Ada Pengajuan Izin/Sakit',
              subtitle: 'Anda belum memiliki riwayat pengajuan sesuai filter saat ini. Gunakan tombol Ajukan Baru untuk membuat pengajuan.',
              actionLabel: 'Ajukan Sekarang',
              onAction: _openCreateForm,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadRequests(page: _currentPage),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_meta != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Menampilkan ${_items.length} dari ${_meta!.total} pengajuan',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ..._items.map(_buildLeaveCard),
          if (_meta != null && _meta!.lastPage > 1) _buildPaginationControls(),
        ],
      ),
    );
  }

  Widget _buildLeaveCard(LeaveRequestModel item) {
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
            border: Border.all(color: AppTheme.borderLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppStatusBadge(label: item.jenisPengajuan),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${item.jumlahHari} hari',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
                  AppStatusBadge(label: item.statusPengajuan),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.date_range_rounded,
                    size: 15,
                    color: AppTheme.primaryNavy,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      item.formattedRentangTanggal,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                item.alasan,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textDark,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'Diajukan: ${item.formattedCreatedAt}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  if (item.hasAttachment)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.attach_file_rounded,
                          size: 13.5,
                          color: AppTheme.infoBlue,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          item.attachmentFileName,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.infoBlue,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              if (item.isApproved) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.successBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.successBorder),
                  ),
                  child: Text(
                    item.catatanHr != null
                        ? 'Disetujui HR — ${item.catatanHr!}'
                        : 'Pengajuan telah diverifikasi dan disetujui HR. Data diproses sesuai ketentuan sistem.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.successGreen,
                      height: 1.35,
                    ),
                  ),
                ),
              ] else if (item.isRejected && item.catatanHr != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.errorBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.errorBorder),
                  ),
                  child: Text(
                    'Catatan HR: ${item.catatanHr!}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.errorDark,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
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
          ),
        ),
      ),
    );
  }

  Widget _buildPaginationControls() {
    final meta = _meta!;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          OutlinedButton.icon(
            onPressed: meta.hasPreviousPage
                ? () => _loadRequests(page: meta.currentPage - 1)
                : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
            label: const Text('Sebelumnya'),
          ),
          Text(
            'Hal. ${meta.currentPage} / ${meta.lastPage}',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
          ),
          OutlinedButton.icon(
            onPressed: meta.hasNextPage
                ? () => _loadRequests(page: meta.currentPage + 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
            label: const Text('Berikutnya'),
          ),
        ],
      ),
    );
  }
}

class _LeaveRequestDetailSheet extends StatefulWidget {
  final LeaveRequestModel initialItem;
  final LeaveRequestService service;

  const _LeaveRequestDetailSheet({
    required this.initialItem,
    required this.service,
  });

  @override
  State<_LeaveRequestDetailSheet> createState() =>
      _LeaveRequestDetailSheetState();
}

class _LeaveRequestDetailSheetState extends State<_LeaveRequestDetailSheet> {
  late LeaveRequestModel _item;
  bool _loading = true;
  String? _warning;

  @override
  void initState() {
    super.initState();
    _item = widget.initialItem;
    _fetchDetail();
  }

  Future<void> _fetchDetail() async {
    if (widget.initialItem.idLeaveRequest <= 0) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    final result = await widget.service.fetchLeaveRequestDetail(
      widget.initialItem.idLeaveRequest,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess && result.item != null) {
        _item = result.item!;
        _warning = null;
      } else {
        _warning = result.message;
      }
    });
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
                    'Detail Pengajuan',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppStatusBadge(label: _item.statusPengajuan),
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
            if (_item.isApproved)
              _buildStatusCallout(
                bg: AppTheme.successBg,
                border: AppTheme.successBorder,
                fg: AppTheme.successGreen,
                icon: Icons.verified_rounded,
                text: 'Pengajuan telah diverifikasi dan disetujui HR. Kehadiran pada rentang tanggal terkait diproses sesuai aturan backend.',
              )
            else if (_item.isRejected)
              _buildStatusCallout(
                bg: AppTheme.errorBg,
                border: AppTheme.errorBorder,
                fg: AppTheme.errorDark,
                icon: Icons.cancel_outlined,
                text: _item.catatanHr != null
                    ? 'Pengajuan ditolak HR. Catatan HR: ${_item.catatanHr!}'
                    : 'Pengajuan ditolak oleh HR.',
              )
            else
              _buildStatusCallout(
                bg: AppTheme.warningBg,
                border: AppTheme.warningBorder,
                fg: AppTheme.warningAmber,
                icon: Icons.hourglass_top_rounded,
                text: 'Pengajuan Anda sedang menunggu keputusan verifikasi HR.',
              ),
            const SizedBox(height: 12),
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
                    label: 'Jenis Pengajuan',
                    value: _item.jenisPengajuan,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Tanggal Mulai',
                    value: _item.formattedTanggalMulai,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Tanggal Selesai',
                    value: _item.formattedTanggalSelesai,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Durasi',
                    value: '${_item.jumlahHari} hari',
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Tanggal Pengajuan',
                    value: _item.formattedCreatedAt,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Lampiran',
                    value: _item.hasAttachment
                        ? _item.attachmentFileName
                        : 'Tidak ada lampiran',
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(label: 'Alasan', value: _item.alasan),
                  if (_item.verifierName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Diverifikasi Oleh',
                      value: _item.verifierName!,
                    ),
                  ],
                  if (_item.verifiedAt != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Waktu Verifikasi',
                      value: _item.formattedVerifiedAt,
                    ),
                  ],
                  if (_item.catatanHr != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Catatan HR',
                      value: _item.catatanHr!,
                      boldValue: true,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Tutup'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCallout({
    required Color bg,
    required Color border,
    required Color fg,
    required IconData icon,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: fg, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
