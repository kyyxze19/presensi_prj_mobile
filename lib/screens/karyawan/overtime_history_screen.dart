import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/overtime_model.dart';
import '../../models/user_model.dart';
import '../../services/overtime_service.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/state_feedback_views.dart';

/// Halaman Catatan Lembur Pribadi Karyawan (`GET /api/overtimes` & `GET /api/overtimes/{id}`).
///
/// KETENTUAN RBAC:
/// - Bersifat read-only untuk Karyawan.
/// - TIDAK menyediakan tombol persetujuan/penolakan lembur (wewenang penuh HR).
class OvertimeHistoryScreen extends StatefulWidget {
  final UserModel user;
  final OvertimeService? overtimeService;

  const OvertimeHistoryScreen({
    super.key,
    required this.user,
    this.overtimeService,
  });

  @override
  State<OvertimeHistoryScreen> createState() => _OvertimeHistoryScreenState();
}

class _OvertimeHistoryScreenState extends State<OvertimeHistoryScreen> {
  static const List<String> _statusOptions = [
    'Semua',
    'Menunggu',
    'Disetujui',
    'Ditolak',
  ];

  late final OvertimeService _overtimeService;
  String _selectedStatus = 'Semua';

  bool _isLoading = true;
  String? _errorMessage;
  List<OvertimeModel> _items = const [];
  OvertimeSummaryModel? _summary;
  PaginatedMeta? _meta;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _overtimeService = widget.overtimeService ?? OvertimeService();
    _loadOvertimes(page: 1);
  }

  Future<void> _loadOvertimes({int? page}) async {
    final targetPage = page ?? _currentPage;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _overtimeService.fetchOvertimes(
      status: _selectedStatus == 'Semua' ? null : _selectedStatus,
      page: targetPage > 1 ? targetPage : null,
    );

    if (!mounted) return;

    setState(() {
      _isLoading = false;
      if (result.isSuccess) {
        _items = result.items;
        _summary = result.summary;
        _meta = result.meta;
        _currentPage = result.meta?.currentPage ?? targetPage;
        _errorMessage = null;
      } else {
        _errorMessage = result.message;
      }
    });
  }

  Future<void> _openDetailSheet(OvertimeModel item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _OvertimeDetailSheet(
        initialItem: item,
        overtimeService: _overtimeService,
      ),
    );

    if (mounted) {
      _loadOvertimes(page: _currentPage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Lembur Pribadi',
        subtitle: 'Riwayat & status verifikasi lembur oleh HR',
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadOvertimes(page: _currentPage),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildStatusFilterBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildStatusFilterBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceWhite,
        border: Border(bottom: BorderSide(color: AppTheme.borderLight)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _statusOptions.map((status) {
            final isSelected = _selectedStatus == status;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(status),
                selected: isSelected,
                selectedColor: AppTheme.goldLight,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? AppTheme.primaryNavy : AppTheme.textMuted,
                ),
                onSelected: (selected) {
                  if (!selected || _selectedStatus == status) return;
                  setState(() => _selectedStatus = status);
                  _loadOvertimes(page: 1);
                },
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const AppLoadingView(message: 'Memuat riwayat lembur pribadi...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Data Lembur',
        message: _errorMessage!,
        onRetry: () => _loadOvertimes(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadOvertimes(page: 1),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            _buildReadOnlyBanner(),
            const SizedBox(height: 16),
            AppEmptyView(
              icon: Icons.more_time_rounded,
              title: 'Belum Ada Catatan Lembur',
              subtitle: _selectedStatus == 'Semua'
                  ? 'Belum terdapat catatan lembur pribadi pada akun Anda.'
                  : 'Tidak ditemukan catatan lembur dengan status $_selectedStatus.',
              actionLabel: 'Muat Ulang',
              onAction: () => _loadOvertimes(page: 1),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadOvertimes(page: _currentPage),
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _buildSummaryCard(),
          const SizedBox(height: 12),
          _buildReadOnlyBanner(),
          const SizedBox(height: 14),
          ..._items.map(_buildOvertimeCard),
          if (_meta != null && _meta!.lastPage > 1) _buildPaginationControls(),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    final totalRecords = _summary?.totalRecords ?? _items.length;
    final totalPotensi =
        _summary?.totalPotensiMenit ??
        _items.fold<int>(0, (acc, e) => acc + (e.durasiPotensiMenit ?? 0));
    final totalDisetujui =
        _summary?.totalDisetujuiMenit ??
        _items.fold<int>(0, (acc, e) => acc + (e.durasiDisetujuiMenit ?? 0));

    return EnterpriseCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: _SummaryMetric(
              label: 'Total Data',
              value: '$totalRecords catatan',
            ),
          ),
          Container(width: 1, height: 34, color: AppColors.border),
          const SizedBox(width: 12),
          Expanded(
            child: _SummaryMetric(
              label: 'Potensi',
              value: AppFormatters.formatDurationMinutes(totalPotensi),
            ),
          ),
          Container(width: 1, height: 34, color: AppColors.border),
          const SizedBox(width: 12),
          Expanded(
            child: _SummaryMetric(
              label: 'Disetujui',
              value: AppFormatters.formatDurationMinutes(totalDisetujui),
              accent: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadOnlyBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.infoBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.infoBorder),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: AppTheme.infoBlue),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Verifikasi dan persetujuan durasi lembur dilakukan oleh HR. Halaman ini menampilkan riwayat lembur pribadi Anda.',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textDark,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOvertimeCard(OvertimeModel item) {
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.formattedTanggal,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Rentang: ${item.formattedRentangJam}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppStatusBadge(label: item.statusOvertime),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.backgroundLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Durasi Potensi',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.formattedDurasiPotensi,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryNavy,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Durasi Disetujui',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.formattedDurasiDisetujui,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: item.isApproved
                                  ? AppTheme.successGreen
                                  : AppTheme.textDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (item.catatanHr != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.warningBg.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.warningBorder),
                  ),
                  child: Text(
                    'Catatan HR: ${item.catatanHr!}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textDark,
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
                ? () => _loadOvertimes(page: meta.currentPage - 1)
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
                ? () => _loadOvertimes(page: meta.currentPage + 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
            label: const Text('Berikutnya'),
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  final String label;
  final String value;
  final bool accent;

  const _SummaryMetric({
    required this.label,
    required this.value,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: accent ? AppColors.success : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _OvertimeDetailSheet extends StatefulWidget {
  final OvertimeModel initialItem;
  final OvertimeService overtimeService;

  const _OvertimeDetailSheet({
    required this.initialItem,
    required this.overtimeService,
  });

  @override
  State<_OvertimeDetailSheet> createState() => _OvertimeDetailSheetState();
}

class _OvertimeDetailSheetState extends State<_OvertimeDetailSheet> {
  late OvertimeModel _item;
  bool _loading = true;
  String? _warning;

  @override
  void initState() {
    super.initState();
    _item = widget.initialItem;
    _fetchDetail();
  }

  Future<void> _fetchDetail() async {
    if (widget.initialItem.idOvertime <= 0) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    final result = await widget.overtimeService.fetchOvertimeDetail(
      widget.initialItem.idOvertime,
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
                    'Detail Lembur Pribadi',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppStatusBadge(label: _item.statusOvertime),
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
                    label: 'Tanggal Lembur',
                    value: _item.formattedTanggal,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Jam Mulai Potensi',
                    value: _item.formattedJamMulai,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Jam Selesai Potensi',
                    value: _item.formattedJamSelesai,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Durasi Potensi',
                    value: _item.formattedDurasiPotensi,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Durasi Disetujui',
                    value: _item.formattedDurasiDisetujui,
                    boldValue: true,
                    valueColor: _item.isApproved
                        ? AppTheme.successGreen
                        : AppTheme.textDark,
                  ),
                  if (_item.locationName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Lokasi Kerja',
                      value: _item.locationName!,
                    ),
                  ],
                  if (_item.approverName != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Verifikator HR',
                      value: _item.approverName!,
                    ),
                  ],
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Catatan HR',
                    value: _item.catatanHr ?? 'Belum ada catatan HR',
                  ),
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
}
