import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/attendance_model.dart';
import '../models/attendance_summary_model.dart';
import '../models/classification_model.dart';
import '../models/user_model.dart';
import '../services/attendance_service.dart';
import '../services/attendance_summary_service.dart';
import '../services/classification_service.dart';
import '../widgets/enterprise_components.dart';

/// Halaman Rekapitulasi Presensi Bulanan (GET /api/attendance-summaries)
///
/// Menampilkan 5 fitur utama yang dipakai model Gaussian Naive Bayes:
/// - jumlah_kehadiran
/// - jumlah_izin
/// - jumlah_sakit
/// - hari_kerja_terverifikasi
/// - persentase_kehadiran
///
/// Aturan tampilan: nilai `null` ditampilkan sebagai `-` (tidak pernah diubah menjadi 0).
class AttendanceSummaryScreen extends StatefulWidget {
  final UserModel user;
  final AttendanceSummaryService? summaryService;
  final ClassificationService? classificationService;
  final AttendanceService? attendanceService;

  const AttendanceSummaryScreen({
    super.key,
    required this.user,
    this.summaryService,
    this.classificationService,
    this.attendanceService,
  });

  @override
  State<AttendanceSummaryScreen> createState() =>
      _AttendanceSummaryScreenState();
}

class _AttendanceSummaryScreenState extends State<AttendanceSummaryScreen> {
  static const Color primaryNavy = AppColors.primary;
  static const Color backgroundLight = AppColors.background;
  static const Color surfaceWhite = AppColors.surface;
  static const Color borderLight = AppColors.border;
  static const Color textDark = AppColors.textPrimary;
  static const Color textMuted = AppColors.textSecondary;

  late final AttendanceSummaryService _summaryService;
  late final ClassificationService _classificationService;
  late final AttendanceService _attendanceService;

  bool _isLoading = true;
  String? _errorMessage;
  List<AttendanceSummaryModel> _summaries = const [];
  AttendanceModel? _todayAttendance;

  int? _selectedMonth;
  int? _selectedYear;

  /// Sesuai RBAC backend Tahap 1–5.1:
  /// - `recalculate` dan `classify` HANYA untuk role `hr` (Admin read-only -> 403 di server).
  /// - Kartu Presensi Hari Ini hanya untuk role `karyawan`.
  bool get _canRecalculate => widget.user.isHr;
  bool get _isKaryawan => widget.user.isKaryawan;

  @override
  void initState() {
    super.initState();
    _summaryService = widget.summaryService ?? AttendanceSummaryService();
    _classificationService =
        widget.classificationService ?? ClassificationService();
    _attendanceService = widget.attendanceService ?? AttendanceService();
    _loadSummaries();
  }

  String? get _activePeriodeFilter {
    if (_selectedYear != null && _selectedMonth != null) {
      return '$_selectedYear-${_selectedMonth!.toString().padLeft(2, '0')}';
    }
    return null;
  }

  Future<void> _loadSummaries() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final summaryFuture = _summaryService.fetchSummaries(
      bulan: _selectedMonth,
      tahun: _selectedYear,
    );
    final todayFuture = _isKaryawan
        ? _attendanceService.fetchTodayAttendance()
        : Future<AttendanceModel?>.value(null);

    final results = await Future.wait([summaryFuture, todayFuture]);
    final result =
        results[0] as AttendanceSummaryResult<List<AttendanceSummaryModel>>;
    final today = results[1] as AttendanceModel?;

    if (!mounted) return;

    if (result.isSuccess) {
      setState(() {
        _summaries = result.data ?? const [];
        _todayAttendance = today;
        _isLoading = false;
      });
    } else {
      setState(() {
        _todayAttendance = today;
        _isLoading = false;
        _errorMessage = result.message;
      });
    }
  }

  Future<void> _showFilterDialog() async {
    final now = DateTime.now();
    int tempMonth = _selectedMonth ?? (now.month == 1 ? 12 : now.month - 1);
    int tempYear = _selectedYear ?? (now.month == 1 ? now.year - 1 : now.year);

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Filter Periode Rekap',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: primaryNavy,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: tempMonth,
                      decoration: const InputDecoration(
                        labelText: 'Bulan',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: List.generate(
                        12,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text(_monthName(i + 1)),
                        ),
                      ),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => tempMonth = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: tempYear,
                      decoration: const InputDecoration(
                        labelText: 'Tahun',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: List.generate(
                        5,
                        (i) => DropdownMenuItem(
                          value: now.year - 2 + i,
                          child: Text('${now.year - 2 + i}'),
                        ),
                      ),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => tempYear = v);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('reset'),
              child: const Text('Semua'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: primaryNavy),
              onPressed: () => Navigator.of(ctx).pop('apply'),
              child: const Text('Terapkan'),
            ),
          ],
        ),
      ),
    );

    if (action == 'reset') {
      setState(() {
        _selectedMonth = null;
        _selectedYear = null;
      });
      await _loadSummaries();
    } else if (action == 'apply') {
      setState(() {
        _selectedMonth = tempMonth;
        _selectedYear = tempYear;
      });
      await _loadSummaries();
    }
  }

  Future<void> _showRecalculateDialog() async {
    final now = DateTime.now();
    int selectedMonth = _selectedMonth ?? now.month;
    int selectedYear = _selectedYear ?? now.year;
    final empController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.calculate_outlined, color: primaryNavy),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Hitung Ulang Rekapitulasi',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Menjalankan POST /api/attendance-summaries/recalculate untuk menghitung ulang fitur rekap periode tertentu.',
                style: TextStyle(fontSize: 12, color: textMuted),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: selectedMonth,
                      decoration: const InputDecoration(
                        labelText: 'Bulan',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: List.generate(
                        12,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text(_monthName(i + 1)),
                        ),
                      ),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedMonth = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: selectedYear,
                      decoration: const InputDecoration(
                        labelText: 'Tahun',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: List.generate(
                        5,
                        (i) => DropdownMenuItem(
                          value: now.year - 2 + i,
                          child: Text('${now.year - 2 + i}'),
                        ),
                      ),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedYear = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: empController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'ID Karyawan (Opsional)',
                  hintText: 'Kosongkan untuk semua karyawan',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: primaryNavy),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Hitung Ulang'),
            ),
          ],
        ),
      ),
    );

    final empId = int.tryParse(empController.text.trim());
    empController.dispose();

    if (confirmed != true || !mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: primaryNavy),
            SizedBox(width: 16),
            Expanded(child: Text('Menghitung ulang rekapitulasi...')),
          ],
        ),
      ),
    );

    final result = await _summaryService.recalculateSummaries(
      bulan: selectedMonth,
      tahun: selectedYear,
      idEmployee: empId,
    );

    if (!mounted) return;
    Navigator.of(context).pop();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor: result.isSuccess
            ? const Color(0xFF047857)
            : const Color(0xFFDC2626),
      ),
    );

    if (result.isSuccess) {
      await _loadSummaries();
    }
  }

  Future<void> _showSummaryDetailSheet(AttendanceSummaryModel summary) async {
    AttendanceSummaryModel activeSummary = summary;

    // Coba ambil detail terbaru via GET /api/attendance-summaries/{id} jika ID valid
    if (summary.idSummary > 0) {
      final detailResult = await _summaryService.fetchSummaryDetail(
        summary.idSummary,
      );
      if (detailResult.isSuccess && detailResult.data != null) {
        activeSummary = detailResult.data!;
      }
    }

    if (!mounted) return;

    await showModalBottomSheet(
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
                    color: borderLight,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                activeSummary.employeeDisplayName,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: primaryNavy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'ID Summary: #${activeSummary.idSummary} • Periode: ${activeSummary.displayPeriode}',
                style: const TextStyle(fontSize: 12, color: textMuted),
              ),
              if (activeSummary.tanggalMulai != null ||
                  activeSummary.tanggalSelesai != null) ...[
                const SizedBox(height: 2),
                Text(
                  'Rentang: ${activeSummary.tanggalMulai ?? "-"} s/d ${activeSummary.tanggalSelesai ?? "-"}',
                  style: const TextStyle(fontSize: 11, color: textMuted),
                ),
              ],
              const SizedBox(height: 14),
              const Divider(color: borderLight),
              const SizedBox(height: 8),
              const Text(
                '5 Fitur Model Gaussian Naïve Bayes',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: primaryNavy,
                ),
              ),
              const SizedBox(height: 8),
              _buildDetailRow(
                'Jumlah Kehadiran',
                AttendanceSummaryModel.formatNullableInt(
                  activeSummary.jumlahKehadiran,
                ),
              ),
              _buildDetailRow(
                'Jumlah Izin',
                AttendanceSummaryModel.formatNullableInt(
                  activeSummary.jumlahIzin,
                ),
              ),
              _buildDetailRow(
                'Jumlah Sakit',
                AttendanceSummaryModel.formatNullableInt(
                  activeSummary.jumlahSakit,
                ),
              ),
              _buildDetailRow(
                'Hari Kerja Terverifikasi',
                AttendanceSummaryModel.formatNullableInt(
                  activeSummary.hariKerjaTerverifikasi,
                ),
              ),
              _buildDetailRow(
                'Persentase Kehadiran',
                activeSummary.formattedPersentaseKehadiran,
                highlight: true,
              ),
              if (activeSummary.jumlahKeterlambatan != null)
                _buildDetailRow(
                  'Jumlah Keterlambatan',
                  '${activeSummary.jumlahKeterlambatan}',
                ),
              if (activeSummary.jumlahAlpha != null)
                _buildDetailRow('Jumlah Alpha', '${activeSummary.jumlahAlpha}'),
              if (activeSummary.durasiJamKerja != null)
                _buildDetailRow(
                  'Total Durasi Kerja',
                  '${activeSummary.durasiJamKerja!.toStringAsFixed(2)} jam',
                ),
              if (activeSummary.kelasAktual != null)
                _buildDetailRow('Kelas Aktual', activeSummary.kelasAktual!),
              if (activeSummary.hasIncompleteFeatures) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: Color(0xFFB45309),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Terdapat fitur yang masih bernilai null (${activeSummary.missingNullFeatures.join(", ")}). '
                          'Nilai null ditampilkan sebagai "-" dan tidak diubah menjadi 0.',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_canRecalculate && activeSummary.idSummary > 0) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: primaryNavy),
                    icon: const Icon(Icons.psychology_outlined, size: 18),
                    label: const Text('Klasifikasi Summary Ini'),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _classifyBySummaryId(activeSummary.idSummary);
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _classifyBySummaryId(int idSummary) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: primaryNavy),
            SizedBox(width: 16),
            Expanded(
              child: Text('Menjalankan klasifikasi Gaussian Naïve Bayes...'),
            ),
          ],
        ),
      ),
    );

    final result = await _classificationService.classify(idSummary: idSummary);
    if (!mounted) return;
    Navigator.of(context).pop();

    if (result.isSuccess && result.data != null) {
      final data = result.data!;
      _showQuickClassifyResultDialog(data);
    } else {
      _showClassifyErrorDialog(result);
    }
  }

  void _showQuickClassifyResultDialog(ClassifyResponseModel data) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Hasil Klasifikasi',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: primaryNavy,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailRow(
                'Kelas Prediksi',
                data.kelasPrediksi ?? '-',
                highlight: true,
              ),
              _buildDetailRow('Versi Model', data.modelVersion ?? '-'),
              _buildDetailRow('Periode', data.periode ?? '-'),
              if (data.skorLogPosterior != null &&
                  data.skorLogPosterior!.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text(
                  'Skor Log-Posterior:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
                const SizedBox(height: 4),
                ...data.skorLogPosterior!.entries.map(
                  (e) => _buildDetailRow(e.key, e.value.toStringAsFixed(2)),
                ),
              ],
              if (data.warning != null && data.warning!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Text(
                    data.warning!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: primaryNavy),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _showClassifyErrorDialog(
    ClassificationApiResult<ClassifyResponseModel> result,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                result.isForbidden
                    ? 'Akses Ditolak (403)'
                    : (result.isNotFound
                          ? 'Rekap Belum Tersedia'
                          : 'Klasifikasi Tidak Dapat Diproses'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: primaryNavy,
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
              result.message,
              style: const TextStyle(fontSize: 13, color: textDark),
            ),
            if (result.hasMissingFeatures) ...[
              const SizedBox(height: 10),
              const Text(
                'Fitur yang masih bernilai NULL:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF991B1B),
                ),
              ),
              const SizedBox(height: 4),
              ...result.missingFeatures.map(
                (f) => Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '• $f',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF991B1B),
                    ),
                  ),
                ),
              ),
            ],
            if (result.isNotFound) ...[
              const SizedBox(height: 10),
              const Text(
                'Silakan jalankan "Hitung Ulang Rekap" terlebih dahulu sebelum melakukan klasifikasi.',
                style: TextStyle(fontSize: 12, color: textMuted),
              ),
            ],
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: primaryNavy),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Rekapitulasi Presensi',
        actions: [
          IconButton(
            tooltip: 'Filter Periode',
            icon: const Icon(Icons.filter_list_rounded),
            onPressed: _showFilterDialog,
          ),
          if (_canRecalculate)
            IconButton(
              tooltip: 'Hitung Ulang Rekap',
              icon: const Icon(
                Icons.calculate_outlined,
                color: AppColors.primary,
              ),
              onPressed: _showRecalculateDialog,
            ),
        ],
      ),
      body: Column(
        children: [
          // Bar status filter & tombol recalculate admin
          Container(
            color: surfaceWhite,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 16,
                  color: primaryNavy,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _activePeriodeFilter != null
                        ? 'Periode: $_activePeriodeFilter'
                        : 'Periode: Semua Periode',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: primaryNavy,
                    ),
                  ),
                ),
                if (_canRecalculate)
                  TextButton.icon(
                    onPressed: _showRecalculateDialog,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text(
                      'Hitung Ulang',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: borderLight),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadSummaries,
              color: primaryNavy,
              child: _buildBody(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: primaryNavy));
    }

    if (_errorMessage != null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: Color(0xFFDC2626),
                  size: 36,
                ),
                const SizedBox(height: 10),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF991B1B),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: primaryNavy),
                  onPressed: _loadSummaries,
                  child: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_summaries.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_isKaryawan && _todayAttendance != null) ...[
            _buildTodayAttendanceBanner(_todayAttendance!),
            const SizedBox(height: 12),
          ],
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: surfaceWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderLight),
            ),
            child: Column(
              children: [
                const Icon(Icons.inbox_outlined, size: 42, color: textMuted),
                const SizedBox(height: 10),
                const Text(
                  'Belum ada data rekapitulasi bulanan.',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _canRecalculate
                      ? 'Tekan "Hitung Ulang" untuk menghitung rekapitulasi bulanan dari catatan presensi harian karyawan.'
                      : 'Rekapitulasi presensi bulanan akan tampil di sini setelah HR menjalankan "Hitung Ulang Rekap" untuk periode bulan terkait.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: textMuted,
                    height: 1.4,
                  ),
                ),
                if (_canRecalculate) ...[
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: primaryNavy),
                    icon: const Icon(Icons.calculate_outlined, size: 18),
                    label: const Text('Hitung Ulang Rekap Sekarang'),
                    onPressed: _showRecalculateDialog,
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    final showTodayHeader = _isKaryawan && _todayAttendance != null;
    final totalItems = _summaries.length + (showTodayHeader ? 1 : 0);

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: totalItems,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (showTodayHeader && index == 0) {
          return _buildTodayAttendanceBanner(_todayAttendance!);
        }
        final summaryIndex = showTodayHeader ? index - 1 : index;
        return _buildSummaryCard(_summaries[summaryIndex]);
      },
    );
  }

  Widget _buildTodayAttendanceBanner(AttendanceModel attendance) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFA7F3D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.today_rounded,
                size: 18,
                color: Color(0xFF047857),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Presensi Hari Ini (${attendance.tanggalPresensi})',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF065F46),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: surfaceWhite,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: Text(
                  attendance.statusKehadiran,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF047857),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Masuk: ${attendance.formattedJamMasuk}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF065F46)),
              ),
              Text(
                'Pulang: ${attendance.formattedJamPulang}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF065F46)),
              ),
            ],
          ),
          if (attendance.waktuPulang != null) ...[
            const SizedBox(height: 4),
            Text(
              'Durasi Kerja: ${attendance.formattedDurasiKerja}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF047857),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryCard(AttendanceSummaryModel summary) {
    return InkWell(
      onTap: () => _showSummaryDetailSheet(summary),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: surfaceWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderLight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.employeeDisplayName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Periode ${summary.displayPeriode} • Summary #${summary.idSummary}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: summary.persentaseKehadiran == null
                        ? backgroundLight
                        : const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: summary.persentaseKehadiran == null
                          ? borderLight
                          : const Color(0xFFA7F3D0),
                    ),
                  ),
                  child: Text(
                    summary.formattedPersentaseKehadiran,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: summary.persentaseKehadiran == null
                          ? textMuted
                          : const Color(0xFF047857),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: borderLight),
            const SizedBox(height: 10),
            Row(
              children: [
                _buildMetricTile(
                  'Kehadiran',
                  AttendanceSummaryModel.formatNullableInt(
                    summary.jumlahKehadiran,
                  ),
                ),
                _buildMetricTile(
                  'Izin',
                  AttendanceSummaryModel.formatNullableInt(summary.jumlahIzin),
                ),
                _buildMetricTile(
                  'Sakit',
                  AttendanceSummaryModel.formatNullableInt(summary.jumlahSakit),
                ),
                _buildMetricTile(
                  'Hari Kerja',
                  AttendanceSummaryModel.formatNullableInt(
                    summary.hariKerjaTerverifikasi,
                  ),
                ),
              ],
            ),
            if (summary.hasIncompleteFeatures) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 14,
                      color: Color(0xFFB45309),
                    ),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Sebagian fitur masih belum tersedia (-)',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: value == '-' ? textMuted : primaryNavy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, color: textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5, color: textMuted)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: highlight ? FontWeight.bold : FontWeight.w600,
                color: value == '-'
                    ? textMuted
                    : (highlight ? const Color(0xFF047857) : primaryNavy),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _monthName(int month) {
    const names = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    return names[(month - 1).clamp(0, 11)];
  }
}
