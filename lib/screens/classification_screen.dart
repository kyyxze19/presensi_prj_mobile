import 'package:flutter/material.dart';

import '../core/network/api_client.dart';
import '../core/theme/app_theme.dart';
import '../models/attendance_summary_model.dart';
import '../models/classification_model.dart';
import '../models/user_model.dart';
import '../services/attendance_summary_service.dart';
import '../services/classification_service.dart';
import '../widgets/enterprise_components.dart';
import 'attendance_summary_screen.dart';
import 'model_evaluation_screen.dart';

/// Mode eksekusi POST /api/classifications/classify (Khusus HR)
enum _ClassifyMode { batchPeriode, singleEmployeePeriode, singleSummary }

/// Halaman Klasifikasi Kedisiplinan (Gaussian Naive Bayes prototype-1.0)
///
/// Menampilkan daftar hasil klasifikasi (`GET /api/classifications`) beserta pagination
/// dan filter kelas/periode, detail beserta `skor_log_posterior`, `model_version`,
/// dan 5 fitur penelitian, serta kontrol eksekusi klasifikasi (khusus HR)
/// dan akses ke halaman Evaluasi Model (Admin & HR).
class ClassificationScreen extends StatefulWidget {
  final UserModel user;
  final ClassificationService? classificationService;
  final AttendanceSummaryService? summaryService;

  const ClassificationScreen({
    super.key,
    required this.user,
    this.classificationService,
    this.summaryService,
  });

  @override
  State<ClassificationScreen> createState() => _ClassificationScreenState();
}

class _ClassificationScreenState extends State<ClassificationScreen> {
  static const Color primaryNavy = AppColors.primary;
  static const Color backgroundLight = AppColors.background;
  static const Color surfaceWhite = AppColors.surface;
  static const Color borderLight = AppColors.border;
  static const Color textDark = AppColors.textPrimary;
  static const Color textMuted = AppColors.textSecondary;

  late final ClassificationService _classificationService;
  late final AttendanceSummaryService _summaryService;

  bool _isLoading = true;
  String? _errorMessage;
  List<ClassificationResultModel> _classifications = const [];
  PaginatedMeta? _pagination;
  int _currentPage = 1;

  int? _filterMonth;
  int? _filterYear;
  String? _filterKelas;

  /// Sesuai RBAC backend Tahap 1–5.1:
  /// - `POST /classifications/classify` HANYA untuk role `hr`.
  /// - `GET /classifications/evaluation` untuk role `admin` & `hr`.
  bool get _canClassify => widget.user.isHr;
  bool get _canViewEvaluation => widget.user.isAdmin || widget.user.isHr;

  @override
  void initState() {
    super.initState();
    _classificationService =
        widget.classificationService ?? ClassificationService();
    _summaryService = widget.summaryService ?? AttendanceSummaryService();
    _loadClassifications();
  }

  String? get _activePeriodeFilter {
    if (_filterYear != null && _filterMonth != null) {
      return '$_filterYear-${_filterMonth!.toString().padLeft(2, '0')}';
    }
    return null;
  }

  Future<void> _loadClassifications({int? page}) async {
    final targetPage = page ?? _currentPage;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = targetPage;
    });

    final result = await _classificationService.fetchClassifications(
      bulan: _filterMonth,
      tahun: _filterYear,
      kelasPrediksi: _filterKelas,
      page: targetPage,
    );

    if (!mounted) return;

    if (result.isSuccess) {
      setState(() {
        _classifications = result.data ?? const [];
        _pagination = result.pagination;
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = result.message;
      });
    }
  }

  void _openEvaluationScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ModelEvaluationScreen(
          user: widget.user,
          classificationService: _classificationService,
        ),
      ),
    );
  }

  void _openAttendanceSummaryScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AttendanceSummaryScreen(
          user: widget.user,
          summaryService: _summaryService,
          classificationService: _classificationService,
        ),
      ),
    );
  }

  Future<void> _showFilterDialog() async {
    final now = DateTime.now();
    int tempMonth = _filterMonth ?? (now.month == 1 ? 12 : now.month - 1);
    int tempYear = _filterYear ?? (now.month == 1 ? now.year - 1 : now.year);
    bool usePeriod = _filterMonth != null && _filterYear != null;
    String? tempKelas = _filterKelas;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Filter Klasifikasi',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: primaryNavy,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Filter Berdasarkan Periode',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                value: usePeriod,
                onChanged: (v) => setDialogState(() => usePeriod = v),
              ),
              if (usePeriod) ...[
                const SizedBox(height: 6),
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
                    const SizedBox(width: 8),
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
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: tempKelas,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Kelas Prediksi',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Semua Kelas'),
                  ),
                  ...ClassificationPeriodValidator.validClasses.map(
                    (kelas) => DropdownMenuItem<String?>(
                      value: kelas,
                      child: Text(kelas),
                    ),
                  ),
                ],
                onChanged: (v) => setDialogState(() => tempKelas = v),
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
        _filterMonth = null;
        _filterYear = null;
        _filterKelas = null;
      });
      await _loadClassifications(page: 1);
    } else if (action == 'apply') {
      setState(() {
        _filterMonth = usePeriod ? tempMonth : null;
        _filterYear = usePeriod ? tempYear : null;
        _filterKelas = tempKelas;
      });
      await _loadClassifications(page: 1);
    }
  }

  /// Dialog eksekusi klasifikasi khusus HR (selalu mematuhi kontrak request backend)
  Future<void> _showExecuteClassifyDialog() async {
    final now = DateTime.now();
    _ClassifyMode mode = _ClassifyMode.batchPeriode;
    int selectedMonth = _filterMonth ?? (now.month == 1 ? 12 : now.month - 1);
    int selectedYear =
        _filterYear ?? (now.month == 1 ? now.year - 1 : now.year);
    final empIdController = TextEditingController();
    final summaryIdController = TextEditingController();
    String? formError;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.psychology_rounded, color: primaryNavy),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Jalankan Klasifikasi',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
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
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: const Text(
                    'Hanya periode yang sudah berakhir (tanggal_selesai < hari ini WIB) yang diizinkan. '
                    'Wajib menyertakan periode atau ID summary.',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E)),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<_ClassifyMode>(
                  initialValue: mode,
                  decoration: const InputDecoration(
                    labelText: 'Mode Klasifikasi',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: _ClassifyMode.batchPeriode,
                      child: Text('Batch 1 Periode (Semua Karyawan)'),
                    ),
                    DropdownMenuItem(
                      value: _ClassifyMode.singleEmployeePeriode,
                      child: Text('1 Karyawan & Periode'),
                    ),
                    DropdownMenuItem(
                      value: _ClassifyMode.singleSummary,
                      child: Text('1 Summary Spesifik (ID Summary)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setDialogState(() {
                        mode = v;
                        formError = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                if (mode != _ClassifyMode.singleSummary) ...[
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
                            if (v != null) {
                              setDialogState(() => selectedMonth = v);
                            }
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
                            if (v != null) {
                              setDialogState(() => selectedYear = v);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                if (mode == _ClassifyMode.singleEmployeePeriode) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: empIdController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'ID Karyawan (Wajib)',
                      hintText: 'Contoh: 1',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                if (mode == _ClassifyMode.singleSummary) ...[
                  TextField(
                    controller: summaryIdController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'ID Summary (Wajib)',
                      hintText: 'Contoh: 1',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                if (formError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    formError!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: primaryNavy),
              onPressed: () {
                if (mode != _ClassifyMode.singleSummary) {
                  final periodError =
                      ClassificationPeriodValidator.validatePeriod(
                        selectedYear,
                        selectedMonth,
                      );
                  if (periodError != null) {
                    setDialogState(() => formError = periodError);
                    return;
                  }
                }
                if (mode == _ClassifyMode.singleEmployeePeriode &&
                    int.tryParse(empIdController.text.trim()) == null) {
                  setDialogState(
                    () => formError = 'ID Karyawan wajib diisi berupa angka.',
                  );
                  return;
                }
                if (mode == _ClassifyMode.singleSummary &&
                    int.tryParse(summaryIdController.text.trim()) == null) {
                  setDialogState(
                    () => formError = 'ID Summary wajib diisi berupa angka.',
                  );
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Proses'),
            ),
          ],
        ),
      ),
    );

    final parsedEmpId = int.tryParse(empIdController.text.trim());
    final parsedSummaryId = int.tryParse(summaryIdController.text.trim());
    empIdController.dispose();
    summaryIdController.dispose();

    if (confirmed != true || !mounted) return;

    final periodeStr =
        '$selectedYear-${selectedMonth.toString().padLeft(2, '0')}';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: primaryNavy),
            SizedBox(width: 16),
            Expanded(
              child: Text('Memproses klasifikasi Gaussian Naïve Bayes...'),
            ),
          ],
        ),
      ),
    );

    late final ClassificationApiResult<ClassifyResponseModel> result;
    switch (mode) {
      case _ClassifyMode.batchPeriode:
        result = await _classificationService.classify(periode: periodeStr);
        break;
      case _ClassifyMode.singleEmployeePeriode:
        result = await _classificationService.classify(
          idEmployee: parsedEmpId,
          periode: periodeStr,
        );
        break;
      case _ClassifyMode.singleSummary:
        result = await _classificationService.classify(
          idSummary: parsedSummaryId,
        );
        break;
    }

    if (!mounted) return;
    Navigator.of(context).pop();

    if (result.isSuccess && result.data != null) {
      await _showClassifySuccessDialog(result.data!);
      await _loadClassifications();
    } else {
      await _showClassifyErrorDialog(result);
    }
  }

  Future<void> _showClassifySuccessDialog(
    ClassifyResponseModel response,
  ) async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Color(0xFF047857)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                response.isBatch
                    ? 'Hasil Klasifikasi Batch'
                    : 'Hasil Klasifikasi',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: primaryNavy,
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
                response.message,
                style: const TextStyle(fontSize: 12.5, color: textDark),
              ),
              const SizedBox(height: 10),
              if (response.warning != null && response.warning!.isNotEmpty) ...[
                _buildWarningBanner(response.warning!),
                const SizedBox(height: 12),
              ],
              if (response.isBatch) ...[
                _buildInfoPair('Periode', response.periode ?? '-'),
                _buildInfoPair('Versi Model', response.modelVersion ?? '-'),
                _buildInfoPair(
                  'Total Diproses',
                  '${response.totalDiproses ?? response.batchData.length}',
                ),
                _buildInfoPair(
                  'Total Ditolak',
                  '${response.totalDitolak ?? response.rejected.length}',
                ),
                if (response.rejected.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Summary Ditolak (Fitur NULL):',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF991B1B),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...response.rejected.map(
                    (r) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Summary #${r.idSummary ?? "-"} (Karyawan #${r.idEmployee ?? "-"})',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            r.message,
                            style: const TextStyle(
                              fontSize: 11,
                              color: textDark,
                            ),
                          ),
                          if (r.missingFeatures.isNotEmpty)
                            Text(
                              'Fitur kosong: ${r.missingFeatures.join(", ")}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFFB91C1C),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ] else ...[
                _buildInfoPair('Periode', response.periode ?? '-'),
                _buildInfoPair(
                  'Kelas Prediksi',
                  response.kelasPrediksi ?? '-',
                  bold: true,
                ),
                _buildInfoPair('Versi Model', response.modelVersion ?? '-'),
                if (response.skorLogPosterior != null &&
                    response.skorLogPosterior!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Skor Log-Posterior per Kelas:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ..._sortedLogEntries(
                    response.skorLogPosterior!,
                  ).map((e) => _buildInfoPair(e.key, _formatLogScore(e.value))),
                ],
                if (response.probabilitasPosterior != null &&
                    response.probabilitasPosterior!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Probabilitas Posterior:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ...response.probabilitasPosterior!.entries.map(
                    (e) => _buildInfoPair(
                      e.key,
                      '${(e.value * 100).toStringAsFixed(2)}%',
                    ),
                  ),
                ],
                if (response.featuresUsed != null &&
                    response.featuresUsed!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Fitur yang Digunakan:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ...response.featuresUsed!.entries.map(
                    (e) => _buildInfoPair(
                      e.key,
                      e.value == null ? '-' : '${e.value}',
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: primaryNavy),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Selesai'),
          ),
        ],
      ),
    );
  }

  Future<void> _showClassifyErrorDialog(
    ClassificationApiResult<ClassifyResponseModel> result,
  ) async {
    await showDialog(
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
                    : (result.isRateLimited
                          ? 'Batas Permintaan Tercapai (429)'
                          : (result.isNotFound
                                ? 'Rekapitulasi Belum Ditemukan'
                                : (result.hasMissingFeatures ||
                                          result.hasRejectedItems
                                      ? 'Fitur Rekap Belum Lengkap'
                                      : 'Klasifikasi Gagal'))),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: primaryNavy,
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
                result.message,
                style: const TextStyle(fontSize: 13, color: textDark),
              ),
              if (result.hasMissingFeatures) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Daftar fitur bernilai NULL (missing_features):',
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
                  ),
                ),
              ],
              if (result.hasRejectedItems) ...[
                const SizedBox(height: 12),
                const Text(
                  'Daftar summary yang ditolak (fitur NULL):',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF991B1B),
                  ),
                ),
                const SizedBox(height: 6),
                ...result.rejected.map(
                  (r) => Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Summary #${r.idSummary ?? "-"} (Karyawan #${r.idEmployee ?? "-"})',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF991B1B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          r.message,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: textDark,
                          ),
                        ),
                        if (r.missingFeatures.isNotEmpty)
                          Text(
                            'Fitur kosong: ${r.missingFeatures.join(", ")}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFFB91C1C),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              if (result.isNotFound) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: const Text(
                    'Rekap presensi untuk karyawan/periode tersebut belum tersedia. '
                    'Silakan jalankan "Hitung Ulang Rekap (Recalculate)" terlebih dahulu.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          if (result.isNotFound)
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _openAttendanceSummaryScreen();
              },
              child: const Text('Buka Rekap & Hitung Ulang'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: primaryNavy),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDetailSheet(ClassificationResultModel item) async {
    ClassificationResultModel detail = item;

    if (item.idClassification > 0) {
      final res = await _classificationService.fetchClassificationDetail(
        item.idClassification,
      );
      if (res.isSuccess && res.data != null) {
        detail = res.data!;
      }
    }

    if (!mounted) return;

    final badgeColor = _kelasColor(detail.kelasPrediksi);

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
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detail.employeeDisplayName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Periode ${detail.displayPeriode} • ${detail.formattedTanggalKlasifikasi}',
                          style: const TextStyle(
                            fontSize: 12,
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
                      color: badgeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: badgeColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      detail.kelasPrediksi,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildWarningBanner(
                detail.warning ??
                    'Model Gaussian Naive Bayes masih berstatus prototipe penelitian (${detail.modelVersion ?? "prototype-1.0"}). '
                        'Hasil klasifikasi merupakan informasi pendukung evaluasi, bukan keputusan disiplin resmi perusahaan.',
              ),
              const SizedBox(height: 14),
              _buildInfoPair('Metode', detail.metode ?? '-'),
              _buildInfoPair('Versi Model', detail.modelVersion ?? '-'),
              if (detail.probabilitasTertinggi != null)
                _buildInfoPair(
                  'Probabilitas Tertinggi',
                  '${(detail.probabilitasTertinggi! * 100).toStringAsFixed(2)}%',
                ),
              _buildInfoPair('ID Klasifikasi', '#${detail.idClassification}'),
              if (detail.skorLogPosterior != null &&
                  detail.skorLogPosterior!.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Divider(color: borderLight),
                const SizedBox(height: 6),
                const Text(
                  'Skor Log-Posterior per Kelas',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Aturan keputusan: kelas dengan nilai log-posterior terbesar dipilih sebagai prediksi.',
                  style: TextStyle(fontSize: 11, color: textMuted),
                ),
                const SizedBox(height: 8),
                ..._sortedLogEntries(detail.skorLogPosterior!).map(
                  (e) => Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: e.key == detail.kelasPrediksi
                          ? const Color(0xFFECFDF5)
                          : backgroundLight,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: e.key == detail.kelasPrediksi
                            ? const Color(0xFFA7F3D0)
                            : borderLight,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          e.key,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: e.key == detail.kelasPrediksi
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: primaryNavy,
                          ),
                        ),
                        Text(
                          _formatLogScore(e.value),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: e.key == detail.kelasPrediksi
                                ? const Color(0xFF047857)
                                : textDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (detail.probabilitasPosterior != null &&
                  detail.probabilitasPosterior!.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text(
                  'Probabilitas Posterior',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
                const SizedBox(height: 6),
                ...detail.probabilitasPosterior!.entries.map(
                  (e) => _buildInfoPair(
                    e.key,
                    '${(e.value * 100).toStringAsFixed(2)}%',
                  ),
                ),
              ],
              if (detail.attendanceSummary != null) ...[
                const SizedBox(height: 12),
                const Divider(color: borderLight),
                const SizedBox(height: 6),
                const Text(
                  'Fitur Rekapitulasi Presensi',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
                const SizedBox(height: 6),
                _buildInfoPair(
                  'Jumlah Kehadiran',
                  AttendanceSummaryModel.formatNullableInt(
                    detail.attendanceSummary!.jumlahKehadiran,
                  ),
                ),
                _buildInfoPair(
                  'Jumlah Izin',
                  AttendanceSummaryModel.formatNullableInt(
                    detail.attendanceSummary!.jumlahIzin,
                  ),
                ),
                _buildInfoPair(
                  'Jumlah Sakit',
                  AttendanceSummaryModel.formatNullableInt(
                    detail.attendanceSummary!.jumlahSakit,
                  ),
                ),
                _buildInfoPair(
                  'Hari Kerja Terverifikasi',
                  AttendanceSummaryModel.formatNullableInt(
                    detail.attendanceSummary!.hariKerjaTerverifikasi,
                  ),
                ),
                _buildInfoPair(
                  'Persentase Kehadiran',
                  detail.attendanceSummary!.formattedPersentaseKehadiran,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Klasifikasi Naïve Bayes',
        actions: [
          IconButton(
            tooltip: 'Filter Periode',
            icon: const Icon(Icons.filter_list_rounded),
            onPressed: _showFilterDialog,
          ),
          if (_canViewEvaluation)
            IconButton(
              tooltip: 'Evaluasi Model',
              icon: const Icon(
                Icons.analytics_outlined,
                color: AppColors.primary,
              ),
              onPressed: _openEvaluationScreen,
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _buildWarningBanner(
              'Status Prototipe Penelitian (Gaussian Naive Bayes prototype-1.0): Label kerja berasal dari label usulan/sementara '
              'dengan distribusi kelas sangat timpang. Hasil merupakan informasi pendukung evaluasi, bukan keputusan disiplin resmi perusahaan.',
            ),
          ),
          if (_canClassify || _canViewEvaluation)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  if (_canClassify)
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryNavy,
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: const Text('Jalankan Klasifikasi'),
                        onPressed: _showExecuteClassifyDialog,
                      ),
                    ),
                  if (_canClassify && _canViewEvaluation)
                    const SizedBox(width: 8),
                  if (_canViewEvaluation)
                    Expanded(
                      flex: _canClassify ? 0 : 1,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primaryNavy,
                          side: const BorderSide(color: primaryNavy),
                        ),
                        icon: const Icon(Icons.analytics_outlined, size: 18),
                        label: const Text('Evaluasi Model'),
                        onPressed: _openEvaluationScreen,
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                const Icon(
                  Icons.filter_alt_outlined,
                  size: 15,
                  color: textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${_activePeriodeFilter != null ? "Periode: $_activePeriodeFilter" : "Periode: Semua Periode"}'
                    '${_filterKelas != null ? " • Kelas: $_filterKelas" : ""}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: textMuted,
                    ),
                  ),
                ),
                if (_pagination != null)
                  Text(
                    'Total ${_pagination!.total} data',
                    style: const TextStyle(fontSize: 11.5, color: textMuted),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _loadClassifications(page: _currentPage),
              color: primaryNavy,
              child: _buildBody(),
            ),
          ),
          if (_pagination != null && _pagination!.lastPage > 1)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                color: surfaceWhite,
                border: Border(top: BorderSide(color: borderLight)),
              ),
              child: Row(
                children: [
                  OutlinedButton(
                    onPressed: _isLoading || !_pagination!.hasPreviousPage
                        ? null
                        : () => _loadClassifications(page: _currentPage - 1),
                    child: const Text('Sebelumnya'),
                  ),
                  Expanded(
                    child: Text(
                      'Hal. ${_pagination!.currentPage} / ${_pagination!.lastPage}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: primaryNavy,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _isLoading || !_pagination!.hasNextPage
                        ? null
                        : () => _loadClassifications(page: _currentPage + 1),
                    child: const Text('Berikutnya'),
                  ),
                ],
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
                  onPressed: _loadClassifications,
                  child: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_classifications.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: surfaceWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderLight),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.psychology_outlined,
                  size: 42,
                  color: textMuted,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Belum ada hasil klasifikasi.',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _canClassify
                      ? 'Tekan "Jalankan Klasifikasi" untuk memproses periode yang sudah berakhir.'
                      : 'Hasil klasifikasi kedisiplinan bulanan akan tampil setelah diproses oleh HR.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: textMuted),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      itemCount: _classifications.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) =>
          _buildClassificationCard(_classifications[index]),
    );
  }

  Widget _buildClassificationCard(ClassificationResultModel item) {
    final badgeColor = _kelasColor(item.kelasPrediksi);

    return InkWell(
      onTap: () => _showDetailSheet(item),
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
                        item.employeeDisplayName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Periode ${item.displayPeriode} • ${item.formattedTanggalKlasifikasi}',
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
                    color: badgeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    item.kelasPrediksi,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: badgeColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (item.metode != null && item.metode!.isNotEmpty)
                  _buildTag(Icons.memory_rounded, item.metode!),
                if (item.modelVersion != null && item.modelVersion!.isNotEmpty)
                  _buildTag(Icons.sell_outlined, 'v: ${item.modelVersion!}'),
                if (item.skorLogPosterior != null &&
                    item.skorLogPosterior!.isNotEmpty)
                  _buildTag(Icons.bar_chart_rounded, 'Log-Posterior tersedia'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTag(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundLight,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderLight),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: textMuted),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontSize: 11, color: textDark)),
        ],
      ),
    );
  }

  Widget _buildWarningBanner(String warningText) {
    return Container(
      width: double.infinity,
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
            Icons.warning_amber_rounded,
            size: 18,
            color: Color(0xFFB45309),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              warningText,
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF92400E),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoPair(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: textMuted)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.bold : FontWeight.w600,
                color: primaryNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<MapEntry<String, double>> _sortedLogEntries(Map<String, double> scores) {
    final entries = scores.entries.toList();
    entries.sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  String _formatLogScore(double score) {
    return score.toStringAsFixed(2);
  }

  Color _kelasColor(String kelas) {
    final normalized = kelas.toLowerCase();
    if (normalized.contains('tidak')) return const Color(0xFFDC2626);
    if (normalized.contains('cukup')) return const Color(0xFFD97706);
    if (normalized.contains('disiplin')) return const Color(0xFF047857);
    return primaryNavy;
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
