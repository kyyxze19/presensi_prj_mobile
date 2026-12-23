import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/classification_model.dart';
import '../models/user_model.dart';
import '../services/classification_service.dart';
import '../widgets/enterprise_components.dart';

/// Halaman Evaluasi & Metadata Model Gaussian Naive Bayes (Admin & HR)
/// Endpoint: GET /api/classifications/evaluation
///
/// Menangani `evaluation == null` dengan aman tanpa crash dan menampilkan:
/// - Status prototipe & pesan dari backend
/// - Banner peringatan (warning) — tidak mengklaim akurasi produksi
/// - `model_info` (versi model, 5 fitur, distribusi data latih in-sample, catatan metodologis)
/// - `audit_data` (ringkasan data summary di database)
/// - Perbedaan tegas antara data latih (in-sample) dan evaluasi pengujian independen (holdout)
class ModelEvaluationScreen extends StatefulWidget {
  final UserModel? user;
  final ClassificationService? classificationService;

  const ModelEvaluationScreen({
    super.key,
    this.user,
    this.classificationService,
  });

  @override
  State<ModelEvaluationScreen> createState() => _ModelEvaluationScreenState();
}

class _ModelEvaluationScreenState extends State<ModelEvaluationScreen> {
  static const Color primaryNavy = AppColors.primary;
  static const Color backgroundLight = AppColors.background;
  static const Color surfaceWhite = AppColors.surface;
  static const Color borderLight = AppColors.border;
  static const Color textDark = AppColors.textPrimary;
  static const Color textMuted = AppColors.textSecondary;

  late final ClassificationService _classificationService;

  bool _isLoading = true;
  String? _errorMessage;
  EvaluationResponseModel? _evaluationData;

  bool get _hasAccess =>
      widget.user == null || widget.user!.isAdmin || widget.user!.isHr;

  @override
  void initState() {
    super.initState();
    _classificationService =
        widget.classificationService ?? ClassificationService();
    if (_hasAccess) {
      _loadEvaluation();
    } else {
      _isLoading = false;
    }
  }

  Future<void> _loadEvaluation() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _classificationService.fetchEvaluation();
    if (!mounted) return;

    if (result.isSuccess && result.data != null) {
      setState(() {
        _evaluationData = result.data;
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = result.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasAccess) {
      return Scaffold(
        backgroundColor: backgroundLight,
        appBar: buildEnterpriseAppBar(title: 'Evaluasi Model'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: surfaceWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 42,
                    color: Color(0xFFDC2626),
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Akses Khusus HR / Admin',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Halaman evaluasi model Gaussian Naïve Bayes hanya dapat diakses oleh role Admin atau HR.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: textMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Evaluasi Model',
        actions: [
          IconButton(
            tooltip: 'Segarkan',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadEvaluation,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadEvaluation,
        color: primaryNavy,
        child: _buildBody(),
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
                  onPressed: _loadEvaluation,
                  child: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final data = _evaluationData;
    if (data == null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: const [Center(child: Text('Data evaluasi tidak tersedia.'))],
      );
    }

    final modelInfo = data.modelInfo;
    final auditData = data.auditData;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Status Prototipe
        EnterpriseCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: const Icon(
                      Icons.science_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Status Model Evaluasi',
                      style: AppTypography.cardTitle,
                    ),
                  ),
                ],
              ),
              if (data.status.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                EnterprisePillBadge(
                  label: data.status,
                  icon: Icons.info_outline_rounded,
                  foregroundColor: AppColors.warningDark,
                  backgroundColor: AppColors.warningSoft,
                  borderColor: AppColors.warningBorder,
                  borderRadius: AppRadius.sm,
                ),
              ],
              if (data.message.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  data.message,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Banner Warning Prototipe
        if (modelInfo?.warning != null && modelInfo!.warning!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF59E0B)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFB45309),
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Peringatan Metodologis Prototipe',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        modelInfo.warning!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF92400E),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 3. Informasi Model (model_info)
        if (modelInfo != null) ...[
          _buildSectionCard(
            title: 'Informasi Model',
            icon: Icons.memory_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow('Nama Model', modelInfo.modelName),
                _buildInfoRow('Versi Model', modelInfo.modelVersion),
                if (modelInfo.trainedAtNote != null)
                  _buildInfoRow('Catatan Data Latih', modelInfo.trainedAtNote!),
                if (modelInfo.decisionRule != null)
                  _buildInfoRow('Aturan Keputusan', modelInfo.decisionRule!),
                if (modelInfo.featureOrder.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Urutan Fitur (5 Fitur):',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...modelInfo.featureOrder.asMap().entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: primaryNavy.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${entry.key + 1}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: primaryNavy,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              entry.value,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: textDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (modelInfo.trainingClassCount.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(color: borderLight),
                  const SizedBox(height: 8),
                  const Text(
                    'Distribusi Kelas Data Latih (Training / In-Sample):',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Data latih in-sample (bukan hasil pengujian independen / out-of-sample).',
                    style: TextStyle(fontSize: 11, color: textMuted),
                  ),
                  const SizedBox(height: 8),
                  ..._buildTrainingDistributionRows(
                    modelInfo.trainingClassCount,
                  ),
                ],
                if (modelInfo.catatanMetodologis.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(color: borderLight),
                  const SizedBox(height: 8),
                  const Text(
                    'Catatan Metodologis:',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...modelInfo.catatanMetodologis.map(
                    (note) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '• ',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: primaryNavy,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              note,
                              style: const TextStyle(
                                fontSize: 12,
                                color: textDark,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 4. Audit Data Database (audit_data)
        if (auditData != null) ...[
          _buildSectionCard(
            title: 'Audit Data Rekapitulasi',
            icon: Icons.fact_check_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _buildCounterBox(
                      'Total Rekap',
                      '${auditData.totalSummaries}',
                    ),
                    const SizedBox(width: 8),
                    _buildCounterBox(
                      'Berlabel',
                      '${auditData.labeledSummaries}',
                    ),
                    const SizedBox(width: 8),
                    _buildCounterBox(
                      'Belum Berlabel',
                      '${auditData.unlabeledSummaries}',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Distribusi Kelas di Database:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
                const SizedBox(height: 6),
                if (auditData.classDistribution.isEmpty)
                  const Text(
                    'Belum ada distribusi kelas berlabel di database.',
                    style: TextStyle(fontSize: 12, color: textMuted),
                  )
                else
                  ...auditData.classDistribution.map(
                    (item) => _buildInfoRow(item.label, '${item.count} sampel'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 5. Status Evaluasi Pengujian Independen / Holdout (aman ketika evaluation == null)
        _buildSectionCard(
          title: 'Evaluasi Pengujian Independen (Holdout)',
          icon: Icons.assessment_outlined,
          child: !data.hasValidEvaluation
              ? Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: backgroundLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: borderLight),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: textMuted,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Evaluasi pengujian independen / holdout belum tersedia (evaluation = null). '
                          'Metrik Accuracy, Precision, Recall, F1-Score, dan Confusion Matrix tidak dihitung '
                          'secara sepihak karena sampel kelas minoritas belum mencukupi untuk pengujian holdout yang valid. '
                          'Akurasi training/in-sample tidak dapat disamakan dengan performa pada data baru.',
                          style: TextStyle(
                            fontSize: 12,
                            color: textDark,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _buildEvaluationMetricWidgets(data.evaluation!),
                ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  List<Widget> _buildTrainingDistributionRows(Map<String, int> counts) {
    final total = counts.values.fold<int>(0, (sum, v) => sum + v);
    return counts.entries.map((entry) {
      final ratio = total > 0 ? entry.value / total : 0.0;
      final pct = (ratio * 100).toStringAsFixed(1);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    entry.key,
                    style: const TextStyle(fontSize: 12, color: textDark),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${entry.value} sampel ($pct%)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio.clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: borderLight,
                color: _classColor(entry.key),
              ),
            ),
          ],
        ),
      );
    }).toList();
  }

  Color _classColor(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('tidak')) return const Color(0xFFDC2626);
    if (lower.contains('cukup')) return const Color(0xFFD97706);
    if (lower.contains('disiplin')) return const Color(0xFF047857);
    return primaryNavy;
  }

  Widget _buildCounterBox(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: backgroundLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderLight),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: primaryNavy,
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
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: primaryNavy),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  List<Widget> _buildEvaluationMetricWidgets(Map<String, dynamic> evaluation) {
    final widgets = <Widget>[];
    evaluation.forEach((key, value) {
      if (value is Map) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Text(
              key,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: primaryNavy,
              ),
            ),
          ),
        );
        value.forEach((subKey, subVal) {
          widgets.add(_buildInfoRow('  $subKey', '${subVal ?? "-"}'));
        });
      } else {
        widgets.add(_buildInfoRow(key, '${value ?? "-"}'));
      }
    });
    return widgets;
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: textMuted),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: primaryNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
