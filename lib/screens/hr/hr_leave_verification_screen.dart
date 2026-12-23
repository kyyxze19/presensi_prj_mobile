import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/leave_request_model.dart';
import '../../models/user_model.dart';
import '../../services/leave_request_service.dart';
import '../../services/pdf_preview_renderer.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/leave_attachment_preview_dialog.dart';
import '../../widgets/state_feedback_views.dart';

/// Halaman Verifikasi Pengajuan Izin & Sakit — KHUSUS ROLE HR (`role == 'hr'`).
///
/// Endpoint terverifikasi:
/// - `GET /api/leave-requests` (filter `jenis_pengajuan`, `status_pengajuan`,
///   `tanggal_mulai`, `tanggal_selesai`, `page`, `per_page`)
/// - `GET /api/leave-requests/{id}` (detail 1 pengajuan)
/// - `GET /api/leave-requests/{id}/attachment` (preview & download lampiran terautentikasi)
/// - `POST /api/leave-requests/{id}/approve` (`{ "catatan_hr": string? }`)
/// - `POST /api/leave-requests/{id}/reject` (`{ "catatan_hr": string? }`)
///
/// KETENTUAN RBAC:
/// - Hanya role `hr` yang dapat mengakses serta menyetujui/menolak pengajuan.
/// - Tombol `Setujui` & `Tolak` HANYA muncul untuk pengajuan berstatus `Menunggu`.
class HrLeaveVerificationScreen extends StatefulWidget {
  final UserModel user;
  final LeaveRequestService? leaveRequestService;
  final LeaveAttachmentSaver? attachmentSaver;
  final PdfPagesRenderer? pdfPagesRenderer;
  final String initialStatus;

  const HrLeaveVerificationScreen({
    super.key,
    required this.user,
    this.leaveRequestService,
    this.attachmentSaver,
    this.pdfPagesRenderer,
    this.initialStatus = 'Semua',
  });

  @override
  State<HrLeaveVerificationScreen> createState() =>
      _HrLeaveVerificationScreenState();
}

class _HrLeaveVerificationScreenState extends State<HrLeaveVerificationScreen> {
  static const List<String> _jenisOptions = ['Semua', 'Izin', 'Sakit'];
  static const List<String> _statusOptions = [
    'Semua',
    'Menunggu',
    'Disetujui',
    'Ditolak',
  ];

  late final LeaveRequestService _service;
  String _selectedJenis = 'Semua';
  late String _selectedStatus;
  DateTime? _tanggalMulai;
  DateTime? _tanggalSelesai;

  bool _isLoading = true;
  String? _errorMessage;
  List<LeaveRequestModel> _items = const [];
  PaginatedMeta? _meta;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _service = widget.leaveRequestService ?? LeaveRequestService();
    _selectedStatus = widget.initialStatus;
    if (widget.user.isHr) {
      _loadRequests(page: 1);
    } else {
      _isLoading = false;
    }
  }

  Future<void> _loadRequests({int? page}) async {
    if (!widget.user.isHr) return;
    final targetPage = page ?? _currentPage;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _service.fetchLeaveRequests(
      jenisPengajuan: _selectedJenis == 'Semua' ? null : _selectedJenis,
      statusPengajuan: _selectedStatus == 'Semua' ? null : _selectedStatus,
      tanggalMulai: _tanggalMulai != null
          ? AppFormatters.toIsoDate(_tanggalMulai!)
          : null,
      tanggalSelesai: _tanggalSelesai != null
          ? AppFormatters.toIsoDate(_tanggalSelesai!)
          : null,
      page: targetPage,
    );

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (result.isSuccess) {
        _items = result.items;
        _meta = result.meta;
        _currentPage = result.meta?.currentPage ?? targetPage;
        _errorMessage = null;
      } else {
        _errorMessage = result.message;
      }
    });
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggalMulai ?? DateTime(now.year, now.month, now.day),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Filter Tanggal Mulai',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _tanggalMulai = picked;
      if (_tanggalSelesai != null && _tanggalSelesai!.isBefore(picked)) {
        _tanggalSelesai = picked;
      }
    });
    _loadRequests(page: 1);
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final minDate = _tanggalMulai ?? DateTime(2020);
    final initial =
        _tanggalSelesai ??
        _tanggalMulai ??
        DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(minDate) ? minDate : initial,
      firstDate: minDate,
      lastDate: DateTime(2035),
      helpText: 'Filter Tanggal Selesai',
    );
    if (picked == null || !mounted) return;
    setState(() => _tanggalSelesai = picked);
    _loadRequests(page: 1);
  }

  void _clearDateFilter() {
    setState(() {
      _tanggalMulai = null;
      _tanggalSelesai = null;
    });
    _loadRequests(page: 1);
  }

  void _resetAllFilters() {
    setState(() {
      _selectedJenis = 'Semua';
      _selectedStatus = 'Semua';
      _tanggalMulai = null;
      _tanggalSelesai = null;
    });
    _loadRequests(page: 1);
  }

  Future<bool> _showDecisionDialog({
    required LeaveRequestModel item,
    required bool isApprove,
  }) async {
    final decided = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _LeaveDecisionDialog(
        item: item,
        isApprove: isApprove,
        service: _service,
      ),
    );
    if (decided == true && mounted) {
      await _loadRequests(page: _currentPage);
      return true;
    }
    return false;
  }

  Future<void> _openDetailSheet(LeaveRequestModel item) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _HrLeaveDetailSheet(
        initialItem: item,
        service: _service,
        attachmentSaver: widget.attachmentSaver,
        pdfPagesRenderer: widget.pdfPagesRenderer,
        onRequestDecision: (currentItem, isApprove) =>
            _showDecisionDialog(item: currentItem, isApprove: isApprove),
      ),
    );
    if (changed == true && mounted) {
      await _loadRequests(page: _currentPage);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.user.isHr) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        appBar: AppBar(title: const Text('Verifikasi Izin & Sakit')),
        body: const AppEmptyView(
          icon: Icons.gpp_bad_outlined,
          title: 'Akses Khusus Role HR',
          subtitle: 'Verifikasi (persetujuan dan penolakan) pengajuan izin serta sakit hanya dapat dilakukan oleh pengguna dengan role Human Resources (HR).',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Verifikasi Izin & Sakit',
        subtitle: 'Operasional HR • Seluruh Karyawan',
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadRequests(page: _currentPage),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterPanel(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilterPanel() {
    final hasDateFilter = _tanggalMulai != null || _tanggalSelesai != null;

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
                const SizedBox(width: 6),
                ..._jenisOptions.map((jenis) {
                  final selected = _selectedJenis == jenis;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(jenis),
                      selected: selected,
                      selectedColor: AppTheme.goldLight,
                      labelStyle: TextStyle(
                        fontSize: 11.5,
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
                const SizedBox(width: 6),
                ..._statusOptions.map((status) {
                  final selected = _selectedStatus == status;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(status),
                      selected: selected,
                      selectedColor: AppTheme.goldLight,
                      labelStyle: TextStyle(
                        fontSize: 11.5,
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
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _FilterDateBox(
                  label: 'Dari',
                  text: _tanggalMulai != null
                      ? AppFormatters.formatShortDateFromIso(
                          AppFormatters.toIsoDate(_tanggalMulai!),
                        )
                      : 'Semua',
                  onTap: _pickStartDate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FilterDateBox(
                  label: 'Sampai',
                  text: _tanggalSelesai != null
                      ? AppFormatters.formatShortDateFromIso(
                          AppFormatters.toIsoDate(_tanggalSelesai!),
                        )
                      : 'Semua',
                  onTap: _pickEndDate,
                ),
              ),
              if (hasDateFilter) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Hapus filter tanggal',
                  icon: const Icon(
                    Icons.clear_rounded,
                    size: 18,
                    color: AppTheme.errorRed,
                  ),
                  onPressed: _clearDateFilter,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const AppLoadingView(message: 'Memuat daftar pengajuan...');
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
              icon: Icons.inbox_outlined,
              title: 'Tidak Ada Pengajuan',
              subtitle: 'Tidak ditemukan pengajuan izin atau sakit sesuai filter yang dipilih.',
              actionLabel: 'Reset Filter',
              onAction: _resetAllFilters,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadRequests(page: _currentPage),
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_meta != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Menampilkan ${_items.length} dari ${_meta!.total} pengajuan karyawan',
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
    final subtitleParts = [
      if (item.employeeCode != null) item.employeeCode!,
      if (item.departmentName != null) item.departmentName!,
    ].join(' • ');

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
            border: Border.all(
              color: item.isPending
                  ? AppTheme.warningBorder
                  : AppTheme.borderLight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.displayEmployeeName,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (subtitleParts.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitleParts,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppStatusBadge(label: item.statusPengajuan),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppStatusBadge(label: item.jenisPengajuan),
                  Text(
                    '${item.formattedRentangTanggal} (${item.jumlahHari} hari)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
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
              if (item.catatanHr != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: item.isRejected
                        ? AppTheme.errorBg
                        : AppTheme.backgroundLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: item.isRejected
                          ? AppTheme.errorBorder
                          : AppTheme.borderLight,
                    ),
                  ),
                  child: Text(
                    'Catatan HR: ${item.catatanHr!}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: item.isRejected
                          ? AppTheme.errorDark
                          : AppTheme.textDark,
                    ),
                  ),
                ),
              ],
              if (item.isPending) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                          side: const BorderSide(color: AppTheme.errorBorder),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () =>
                            _showDecisionDialog(item: item, isApprove: false),
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const Text('Tolak'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.successGreen,
                          foregroundColor: AppTheme.surfaceWhite,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () =>
                            _showDecisionDialog(item: item, isApprove: true),
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text('Setujui'),
                      ),
                    ),
                  ],
                ),
              ] else ...[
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Row(
        children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: meta.hasPreviousPage
                ? () => _loadRequests(page: meta.currentPage - 1)
                : null,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.chevron_left_rounded, size: 16),
                Text('Sebelumnya', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  'Hal. ${meta.currentPage} / ${meta.lastPage}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                Text(
                  'Total ${meta.total} data',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: meta.hasNextPage
                ? () => _loadRequests(page: meta.currentPage + 1)
                : null,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Berikutnya', style: TextStyle(fontSize: 12)),
                Icon(Icons.chevron_right_rounded, size: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterDateBox extends StatelessWidget {
  final String label;
  final String text;
  final VoidCallback onTap;

  const _FilterDateBox({
    required this.label,
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppTheme.backgroundLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.borderLight),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.date_range_rounded,
              size: 14,
              color: AppTheme.primaryNavy,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeaveDecisionDialog extends StatefulWidget {
  final LeaveRequestModel item;
  final bool isApprove;
  final LeaveRequestService service;

  const _LeaveDecisionDialog({
    required this.item,
    required this.isApprove,
    required this.service,
  });

  @override
  State<_LeaveDecisionDialog> createState() => _LeaveDecisionDialogState();
}

class _LeaveDecisionDialogState extends State<_LeaveDecisionDialog> {
  final _noteController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final result = widget.isApprove
        ? await widget.service.approveLeaveRequest(
            widget.item.idLeaveRequest,
            catatanHr: _noteController.text,
          )
        : await widget.service.rejectLeaveRequest(
            widget.item.idLeaveRequest,
            catatanHr: _noteController.text,
          );

    if (!mounted) return;

    if (result.isSuccess) {
      final syncedInfo =
          widget.isApprove && result.syncedAttendanceDates.isNotEmpty
          ? ' (${result.syncedAttendanceDates.length} tanggal tersinkron ke presensi)'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${result.message}$syncedInfo'),
          backgroundColor: widget.isApprove
              ? AppTheme.successGreen
              : AppTheme.primaryNavy,
          duration: const Duration(seconds: 3),
        ),
      );
      Navigator.of(context).pop(true);
      return;
    }

    setState(() {
      _isSubmitting = false;
      _errorMessage = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isApprove = widget.isApprove;
    final accentColor = isApprove ? AppTheme.successGreen : AppTheme.errorRed;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(
            isApprove
                ? Icons.check_circle_outline_rounded
                : Icons.cancel_outlined,
            color: accentColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isApprove ? 'Setujui Pengajuan' : 'Tolak Pengajuan',
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryNavy,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isApprove
                  ? 'Apakah Anda yakin ingin menyetujui pengajuan ${widget.item.jenisPengajuan} milik ${widget.item.displayEmployeeName} (${widget.item.formattedRentangTanggal})?'
                  : 'Apakah Anda yakin ingin menolak pengajuan ${widget.item.jenisPengajuan} milik ${widget.item.displayEmployeeName} (${widget.item.formattedRentangTanggal})?',
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textDark,
                height: 1.4,
              ),
            ),
            if (isApprove) ...[
              const SizedBox(height: 8),
              const Text(
                'Persetujuan akan menyinkronkan status kehadiran pada rentang tanggal terkait sesuai aturan backend.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('field_catatan_hr'),
              controller: _noteController,
              enabled: !_isSubmitting,
              maxLines: 3,
              maxLength: 1000,
              decoration: InputDecoration(
                labelText: 'Catatan HR (Opsional)',
                hintText: isApprove
                    ? 'Contoh: Surat dokter telah diverifikasi'
                    : 'Contoh: Lampiran bukti belum lengkap',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.errorBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.errorBorder),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.errorDark,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: accentColor),
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.surfaceWhite,
                  ),
                )
              : Text(isApprove ? 'Konfirmasi Setujui' : 'Konfirmasi Tolak'),
        ),
      ],
    );
  }
}

class _HrLeaveDetailSheet extends StatefulWidget {
  final LeaveRequestModel initialItem;
  final LeaveRequestService service;
  final LeaveAttachmentSaver? attachmentSaver;
  final PdfPagesRenderer? pdfPagesRenderer;
  final Future<bool> Function(LeaveRequestModel item, bool isApprove)
  onRequestDecision;

  const _HrLeaveDetailSheet({
    required this.initialItem,
    required this.service,
    this.attachmentSaver,
    this.pdfPagesRenderer,
    required this.onRequestDecision,
  });

  @override
  State<_HrLeaveDetailSheet> createState() => _HrLeaveDetailSheetState();
}

class _HrLeaveDetailSheetState extends State<_HrLeaveDetailSheet> {
  late LeaveRequestModel _item;
  bool _loading = true;
  bool _hasChanged = false;
  bool _isDownloadingAttachment = false;
  String? _warning;
  String? _attachmentNotice;
  bool _attachmentNoticeIsError = false;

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

    setState(() => _loading = true);
    final res = await widget.service.fetchLeaveRequestDetail(
      widget.initialItem.idLeaveRequest,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.isSuccess && res.item != null) {
        _item = res.item!;
        _warning = null;
      } else {
        _warning = res.message;
      }
    });
  }

  Future<void> _handleDecision(bool isApprove) async {
    final ok = await widget.onRequestDecision(_item, isApprove);
    if (!mounted || !ok) return;
    _hasChanged = true;
    await _fetchDetail();
  }

  Future<void> _openAttachmentPreview() async {
    if (!_item.hasAttachment) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LeaveAttachmentPreviewPage(
          item: _item,
          service: widget.service,
          attachmentSaver: widget.attachmentSaver,
          pdfPagesRenderer: widget.pdfPagesRenderer,
        ),
      ),
    );
  }

  Future<void> _downloadAttachment() async {
    if (!_item.hasAttachment || _isDownloadingAttachment) return;
    setState(() {
      _isDownloadingAttachment = true;
      _attachmentNotice = null;
      _attachmentNoticeIsError = false;
    });

    final result = await widget.service.fetchAttachment(
      _item.idLeaveRequest,
      download: true,
      fallbackFileName: _item.attachmentFileName,
    );

    if (!mounted) return;

    if (!result.isSuccess || result.file == null) {
      setState(() {
        _isDownloadingAttachment = false;
        _attachmentNotice = result.message;
        _attachmentNoticeIsError = true;
      });
      _showDownloadSnackBar(result.message, isError: true);
      return;
    }

    try {
      final saver =
          widget.attachmentSaver ?? LeaveRequestService.saveAttachmentFile;
      final savedLocation = await saver(result.file!);
      if (!mounted) return;

      if (savedLocation == null || savedLocation.trim().isEmpty) {
        setState(() {
          _isDownloadingAttachment = false;
          _attachmentNotice = 'Penyimpanan lampiran dibatalkan.';
          _attachmentNoticeIsError = false;
        });
        _showDownloadSnackBar(
          'Penyimpanan lampiran dibatalkan.',
          isError: false,
        );
        return;
      }

      final successMsg =
          'Lampiran "${result.file!.filename}" berhasil disimpan.';
      setState(() {
        _isDownloadingAttachment = false;
        _attachmentNotice = successMsg;
        _attachmentNoticeIsError = false;
      });
      _showDownloadSnackBar(successMsg, isError: false);
    } catch (_) {
      if (!mounted) return;
      const errMsg = 'Gagal menyimpan file lampiran ke perangkat.';
      setState(() {
        _isDownloadingAttachment = false;
        _attachmentNotice = errMsg;
        _attachmentNoticeIsError = true;
      });
      _showDownloadSnackBar(errMsg, isError: true);
    }
  }

  void _showDownloadSnackBar(String message, {required bool isError}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.danger : AppColors.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildAttachmentSection() {
    if (!_item.hasAttachment) {
      return Container(
        key: const Key('section_no_attachment'),
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: const Row(
          children: [
            Icon(
              Icons.attach_file_outlined,
              color: AppColors.textSecondary,
              size: 20,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lampiran Pendukung',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Pengajuan ini tidak memiliki dokumen pendukung.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final isPdf = _item.isPdfAttachment;
    return Container(
      key: const Key('section_has_attachment'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.infoBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isPdf ? AppColors.dangerSoft : AppColors.infoSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isPdf ? Icons.picture_as_pdf_rounded : Icons.image_outlined,
                  color: isPdf ? AppColors.danger : AppColors.info,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Lampiran Pendukung',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _item.attachmentFileName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    EnterprisePillBadge(
                      label: _item.attachmentTypeLabel,
                      backgroundColor: isPdf
                          ? AppColors.dangerSoft
                          : AppColors.infoSoft,
                      foregroundColor: isPdf
                          ? AppColors.danger
                          : AppColors.info,
                      borderColor: isPdf
                          ? AppColors.dangerBorder
                          : AppColors.infoBorder,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('btn_preview_attachment'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.surface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                  onPressed: _openAttachmentPreview,
                  icon: const Icon(Icons.visibility_outlined, size: 17),
                  label: const Text(
                    'Lihat Lampiran',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('btn_download_attachment'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primaryBorder),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                  onPressed: _isDownloadingAttachment
                      ? null
                      : _downloadAttachment,
                  icon: _isDownloadingAttachment
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_rounded, size: 17),
                  label: Text(
                    _isDownloadingAttachment
                        ? 'Mengunduh...'
                        : 'Unduh Lampiran',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          if (_attachmentNotice != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _attachmentNoticeIsError
                    ? AppColors.dangerSoft
                    : AppColors.successSoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _attachmentNoticeIsError
                      ? AppColors.dangerBorder
                      : AppColors.successBorder,
                ),
              ),
              child: Text(
                _attachmentNotice!,
                style: TextStyle(
                  fontSize: 12,
                  color: _attachmentNoticeIsError
                      ? AppColors.danger
                      : AppColors.success,
                ),
              ),
            ),
          ],
        ],
      ),
    );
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
                    'Detail Pengajuan Karyawan',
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
                    label: 'Nama Karyawan',
                    value: _item.displayEmployeeName,
                    boldValue: true,
                  ),
                  if (_item.employeeCode != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Kode Karyawan',
                      value: _item.employeeCode!,
                    ),
                  ],
                  if (_item.departmentName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Departemen',
                      value: _item.departmentName!,
                    ),
                  ],
                  const Divider(height: 10),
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
            const SizedBox(height: 12),
            _buildAttachmentSection(),
            if (_item.isPending) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.errorRed,
                        side: const BorderSide(color: AppTheme.errorBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () => _handleDecision(false),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Tolak'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.successGreen,
                        foregroundColor: AppTheme.surfaceWhite,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () => _handleDecision(true),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Setujui'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                ),
                onPressed: () => Navigator.of(context).pop(_hasChanged),
                child: const Text('Tutup'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
