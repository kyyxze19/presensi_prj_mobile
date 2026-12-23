import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/attendance_model.dart';
import '../../models/user_model.dart';
import '../../services/attendance_service.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/state_feedback_views.dart';

/// Halaman Riwayat Presensi Harian khusus Karyawan (`GET /api/attendances`).
class AttendanceHistoryScreen extends StatefulWidget {
  final UserModel user;
  final AttendanceService? attendanceService;
  final int? initialMonth;
  final int? initialYear;

  const AttendanceHistoryScreen({
    super.key,
    required this.user,
    this.attendanceService,
    this.initialMonth,
    this.initialYear,
  });

  @override
  State<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  static const List<String> _statusOptions = [
    'Semua',
    'Hadir',
    'Terlambat',
    'Izin',
    'Sakit',
    'Alpha',
  ];

  late final AttendanceService _attendanceService;
  late int? _selectedMonth;
  late int _selectedYear;
  String _selectedStatus = 'Semua';

  bool _isLoading = true;
  String? _errorMessage;
  List<AttendanceModel> _items = const [];
  PaginatedMeta? _meta;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _attendanceService = widget.attendanceService ?? AttendanceService();
    _selectedMonth = widget.initialMonth ?? now.month;
    _selectedYear = widget.initialYear ?? now.year;
    _loadHistory(page: 1);
  }

  Future<void> _loadHistory({int? page}) async {
    final targetPage = page ?? _currentPage;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _attendanceService.fetchAttendanceHistory(
      bulan: _selectedMonth,
      tahun: _selectedYear,
      statusKehadiran: _selectedStatus == 'Semua' ? null : _selectedStatus,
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

    // Pastikan hanya menampilkan presensi milik karyawan yang sedang login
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

  Future<void> _openDetailSheet(AttendanceModel item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _AttendanceDetailSheet(
        initialItem: item,
        attendanceService: _attendanceService,
      ),
    );

    if (mounted) {
      _loadHistory(page: _currentPage);
    }
  }

  List<int> _availableYears() {
    final currentYear = DateTime.now().year;
    final years = <int>{
      currentYear,
      currentYear - 1,
      currentYear - 2,
      _selectedYear,
    }.toList()..sort((a, b) => b.compareTo(a));
    return years;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Riwayat Presensi Harian',
        subtitle: 'Data presensi pribadi Anda',
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadHistory(page: _currentPage),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    final years = _availableYears();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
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
                flex: 3,
                child: DropdownButtonFormField<int?>(
                  initialValue: _selectedMonth,
                  isDense: true,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Bulan',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text(
                        'Semua Bulan',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ...List.generate(
                      12,
                      (index) => DropdownMenuItem<int?>(
                        value: index + 1,
                        child: Text(
                          AppFormatters.monthName(index + 1),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() => _selectedMonth = value);
                    _loadHistory(page: 1);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int>(
                  initialValue: _selectedYear,
                  isDense: true,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Tahun',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  items: years
                      .map(
                        (y) => DropdownMenuItem<int>(
                          value: y,
                          child: Text(
                            y.toString(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _selectedYear = value);
                    _loadHistory(page: 1);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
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
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected
                          ? AppTheme.primaryNavy
                          : AppTheme.textMuted,
                    ),
                    onSelected: (selected) {
                      if (!selected || _selectedStatus == status) return;
                      setState(() => _selectedStatus = status);
                      _loadHistory(page: 1);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const AppLoadingView(message: 'Memuat riwayat presensi harian...');
    }

    if (_errorMessage != null) {
      return AppErrorView(
        title: 'Gagal Memuat Riwayat Presensi',
        message: _errorMessage!,
        onRetry: () => _loadHistory(page: _currentPage),
      );
    }

    if (_items.isEmpty) {
      final periodeLabel = _selectedMonth != null
          ? '${AppFormatters.monthName(_selectedMonth!)} $_selectedYear'
          : 'Tahun $_selectedYear';
      return RefreshIndicator(
        onRefresh: () => _loadHistory(page: 1),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 24),
            AppEmptyView(
              icon: Icons.event_busy_rounded,
              title: 'Belum Ada Riwayat Presensi',
              subtitle:
                  'Tidak ditemukan catatan presensi pribadi untuk periode $periodeLabel'
                  '${_selectedStatus != 'Semua' ? ' dengan status $_selectedStatus' : ''}.',
              actionLabel: 'Muat Ulang',
              onAction: () => _loadHistory(page: 1),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadHistory(page: _currentPage),
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_meta != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Menampilkan ${_items.length} dari ${_meta!.total} catatan presensi',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ..._items.map(_buildAttendanceCard),
          if (_meta != null && _meta!.lastPage > 1) _buildPaginationControls(),
        ],
      ),
    );
  }

  Widget _buildAttendanceCard(AttendanceModel item) {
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
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        if (item.location != null) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 13.5,
                                color: AppTheme.textMuted,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  item.location!.namaLokasi,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppStatusBadge(label: item.statusKehadiran),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.backgroundLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _TimeColumn(
                        label: 'Jam Masuk',
                        value: item.formattedJamMasuk,
                        icon: Icons.login_rounded,
                        iconColor: AppTheme.successGreen,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 30,
                      color: AppTheme.borderLight,
                    ),
                    Expanded(
                      child: _TimeColumn(
                        label: 'Jam Pulang',
                        value: item.formattedJamPulang,
                        icon: Icons.logout_rounded,
                        iconColor: AppTheme.warningAmber,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.timer_outlined,
                    size: 14,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Durasi: ${item.formattedDurasiKerja}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textDark,
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'Detail',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const Icon(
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
                ? () => _loadHistory(page: meta.currentPage - 1)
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
                ? () => _loadHistory(page: meta.currentPage + 1)
                : null,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
            label: const Text('Berikutnya'),
          ),
        ],
      ),
    );
  }
}

class _TimeColumn extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;

  const _TimeColumn({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: iconColor),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
          ),
        ],
      ),
    );
  }
}

class _AttendanceDetailSheet extends StatefulWidget {
  final AttendanceModel initialItem;
  final AttendanceService attendanceService;

  const _AttendanceDetailSheet({
    required this.initialItem,
    required this.attendanceService,
  });

  @override
  State<_AttendanceDetailSheet> createState() => _AttendanceDetailSheetState();
}

class _AttendanceDetailSheetState extends State<_AttendanceDetailSheet> {
  late AttendanceModel _item;
  bool _loadingDetail = true;
  String? _detailWarning;

  @override
  void initState() {
    super.initState();
    _item = widget.initialItem;
    _fetchDetail();
  }

  Future<void> _fetchDetail() async {
    if (widget.initialItem.idAttendance <= 0) {
      if (mounted) setState(() => _loadingDetail = false);
      return;
    }

    final result = await widget.attendanceService.fetchAttendanceDetail(
      widget.initialItem.idAttendance,
    );

    if (!mounted) return;
    setState(() {
      _loadingDetail = false;
      if (result.isSuccess && result.data != null) {
        _item = result.data!;
        _detailWarning = null;
      } else {
        _detailWarning = result.message;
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
                    'Detail Presensi Harian',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppStatusBadge(label: _item.statusKehadiran),
              ],
            ),
            if (_loadingDetail) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(
                minHeight: 2.5,
                color: AppTheme.primaryNavy,
              ),
            ],
            if (_detailWarning != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: Text(
                  'Menampilkan data ringkas. Detail terbaru gagal dimuat: $_detailWarning',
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
                    label: 'Tanggal',
                    value: _item.formattedTanggal,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Jam Masuk',
                    value: _item.formattedJamMasuk,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Jam Pulang',
                    value: _item.formattedJamPulang,
                    boldValue: true,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Durasi Kerja',
                    value: _item.formattedDurasiKerja,
                  ),
                  const Divider(height: 10),
                  DetailInfoRow(
                    label: 'Lokasi Kantor',
                    value: _item.location?.namaLokasi ?? '-',
                  ),
                  if (_item.jarakMasukMeter != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Jarak Check-In',
                      value:
                          '${_item.jarakMasukMeter!.toStringAsFixed(1)} meter',
                    ),
                  ],
                  if (_item.latitudeMasuk != null &&
                      _item.longitudeMasuk != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Koordinat Masuk',
                      value:
                          '${_item.latitudeMasuk!.toStringAsFixed(6)}, ${_item.longitudeMasuk!.toStringAsFixed(6)}',
                    ),
                  ],
                  if (_item.latitudePulang != null &&
                      _item.longitudePulang != null) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Koordinat Pulang',
                      value:
                          '${_item.latitudePulang!.toStringAsFixed(6)}, ${_item.longitudePulang!.toStringAsFixed(6)}',
                    ),
                  ],
                  if (_item.overtimeStatus != null &&
                      _item.overtimeStatus!.trim().isNotEmpty) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Status Lembur',
                      value: _item.overtimeStatus!,
                      boldValue: true,
                    ),
                  ],
                  if (_item.keterangan != null &&
                      _item.keterangan!.trim().isNotEmpty) ...[
                    const Divider(height: 10),
                    DetailInfoRow(
                      label: 'Keterangan',
                      value: _item.keterangan!.trim(),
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
}
