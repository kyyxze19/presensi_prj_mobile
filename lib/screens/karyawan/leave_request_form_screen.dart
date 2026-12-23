import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/leave_request_model.dart';
import '../../models/user_model.dart';
import '../../services/leave_request_service.dart';
import '../../widgets/enterprise_components.dart';

/// Callback abstrak pemilih file lampiran agar mudah diuji (testable) dan aman di Android.
typedef AttachmentPickerCallback = Future<PickedAttachment?> Function();

/// Halaman Form Pengajuan Izin / Sakit Karyawan (`POST /api/leave-requests`).
class LeaveRequestFormScreen extends StatefulWidget {
  final UserModel user;
  final LeaveRequestService? leaveRequestService;
  final AttachmentPickerCallback? onPickAttachment;
  final DateTime? initialStartDate;
  final DateTime? initialEndDate;

  const LeaveRequestFormScreen({
    super.key,
    required this.user,
    this.leaveRequestService,
    this.onPickAttachment,
    this.initialStartDate,
    this.initialEndDate,
  });

  @override
  State<LeaveRequestFormScreen> createState() => _LeaveRequestFormScreenState();
}

class _LeaveRequestFormScreenState extends State<LeaveRequestFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _alasanController = TextEditingController();

  late final LeaveRequestService _service;
  String _jenisPengajuan = 'Izin';
  late DateTime _tanggalMulai;
  late DateTime _tanggalSelesai;
  PickedAttachment? _attachment;

  bool _isPickingFile = false;
  bool _isSubmitting = false;
  String? _dateError;
  String? _attachmentError;
  String? _submitError;
  Map<String, List<String>> _fieldErrors = const {};

  @override
  void initState() {
    super.initState();
    _service = widget.leaveRequestService ?? LeaveRequestService();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _tanggalMulai = widget.initialStartDate ?? today;
    _tanggalSelesai = widget.initialEndDate ?? _tanggalMulai;
  }

  @override
  void dispose() {
    _alasanController.dispose();
    super.dispose();
  }

  int get _durationDays {
    final start = DateTime(
      _tanggalMulai.year,
      _tanggalMulai.month,
      _tanggalMulai.day,
    );
    final end = DateTime(
      _tanggalSelesai.year,
      _tanggalSelesai.month,
      _tanggalSelesai.day,
    );
    return end.difference(start).inDays + 1;
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggalMulai,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Pilih Tanggal Mulai',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _tanggalMulai = picked;
      if (_tanggalSelesai.isBefore(_tanggalMulai)) {
        _tanggalSelesai = _tanggalMulai;
      }
      _dateError = LeaveRequestValidator.validateDateRange(
        _tanggalMulai,
        _tanggalSelesai,
      );
      _submitError = null;
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggalSelesai.isBefore(_tanggalMulai)
          ? _tanggalMulai
          : _tanggalSelesai,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Pilih Tanggal Selesai',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _tanggalSelesai = picked;
      _dateError = LeaveRequestValidator.validateDateRange(
        _tanggalMulai,
        _tanggalSelesai,
      );
      _submitError = null;
    });
  }

  Future<PickedAttachment?> _defaultPickAttachment() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Pilih Lampiran (PDF, JPG, JPEG, PNG • Maks. 2 MB)',
      type: FileType.custom,
      allowedExtensions: LeaveRequestValidator.allowedExtensions,
    );
    if (picked == null) return null;

    final bytes = await picked.readAsBytes();
    final size = await picked.length() ?? bytes.length;

    return PickedAttachment(
      fileName: picked.name,
      bytes: bytes,
      sizeBytes: size,
      path: picked.path,
    );
  }

  Future<void> _handlePickAttachment() async {
    if (_isPickingFile || _isSubmitting) return;
    setState(() {
      _isPickingFile = true;
      _attachmentError = null;
      _submitError = null;
    });

    try {
      final picker = widget.onPickAttachment ?? _defaultPickAttachment;
      final selected = await picker();
      if (!mounted) return;

      if (selected == null) {
        setState(() => _isPickingFile = false);
        return;
      }

      final validationErr = LeaveRequestValidator.validateAttachment(selected);
      if (validationErr != null) {
        setState(() {
          _isPickingFile = false;
          _attachmentError = validationErr;
        });
        return;
      }

      setState(() {
        _isPickingFile = false;
        _attachment = selected;
        _attachmentError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isPickingFile = false;
        _attachmentError = 'Gagal membaca file dari perangkat. Pastikan izin penyimpanan tersedia lalu coba lagi.';
      });
    }
  }

  void _removeAttachment() {
    setState(() {
      _attachment = null;
      _attachmentError = null;
    });
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;

    final formValid = _formKey.currentState?.validate() ?? false;
    final dateErr = LeaveRequestValidator.validateDateRange(
      _tanggalMulai,
      _tanggalSelesai,
    );
    final fileErr = LeaveRequestValidator.validateAttachment(_attachment);

    setState(() {
      _dateError = dateErr;
      _attachmentError = fileErr;
      _submitError = null;
      _fieldErrors = const {};
    });

    if (!formValid || dateErr != null || fileErr != null) {
      return;
    }

    setState(() => _isSubmitting = true);

    final result = await _service.submitLeaveRequest(
      jenisPengajuan: _jenisPengajuan,
      tanggalMulai: _tanggalMulai,
      tanggalSelesai: _tanggalSelesai,
      alasan: _alasanController.text.trim(),
      attachment: _attachment,
    );

    if (!mounted) return;

    if (result.isSuccess) {
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: AppTheme.successGreen,
          duration: const Duration(seconds: 3),
        ),
      );
      Navigator.of(context).pop(true);
      return;
    }

    setState(() {
      _isSubmitting = false;
      _submitError = result.message;
      _fieldErrors = result.fieldErrors;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isSakit = _jenisPengajuan == 'Sakit';

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Ajukan Izin / Sakit',
        subtitle: 'Verifikasi dilakukan oleh HR',
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_submitError != null) ...[
              _buildErrorBanner(_submitError!, _fieldErrors),
              const SizedBox(height: 14),
            ],
            _buildSectionCard(
              title: 'Jenis Pengajuan',
              icon: Icons.category_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _TypeOptionButton(
                          label: 'Izin',
                          icon: Icons.event_note_rounded,
                          selected: _jenisPengajuan == 'Izin',
                          onTap: _isSubmitting
                              ? null
                              : () => setState(() => _jenisPengajuan = 'Izin'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _TypeOptionButton(
                          label: 'Sakit',
                          icon: Icons.medical_services_outlined,
                          selected: _jenisPengajuan == 'Sakit',
                          onTap: _isSubmitting
                              ? null
                              : () => setState(() => _jenisPengajuan = 'Sakit'),
                        ),
                      ),
                    ],
                  ),
                  if (isSakit) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.infoBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.infoBorder),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: AppTheme.infoBlue,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Untuk pengajuan Sakit, disarankan melampirkan surat keterangan dokter atau bukti pendukung (PDF/JPG/PNG, maks. 2 MB).',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.textDark,
                                height: 1.35,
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
            const SizedBox(height: 14),
            _buildSectionCard(
              title: 'Rentang Tanggal',
              icon: Icons.date_range_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _DateFieldTile(
                          label: 'Tanggal Mulai',
                          dateText: AppFormatters.formatShortDateFromIso(
                            AppFormatters.toIsoDate(_tanggalMulai),
                          ),
                          onTap: _isSubmitting ? null : _pickStartDate,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DateFieldTile(
                          label: 'Tanggal Selesai',
                          dateText: AppFormatters.formatShortDateFromIso(
                            AppFormatters.toIsoDate(_tanggalSelesai),
                          ),
                          onTap: _isSubmitting ? null : _pickEndDate,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_dateError != null)
                    Text(
                      _dateError!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.errorRed,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    Text(
                      'Durasi pengajuan: $_durationDays hari kalender',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _buildSectionCard(
              title: 'Alasan / Keterangan',
              icon: Icons.notes_rounded,
              child: TextFormField(
                controller: _alasanController,
                enabled: !_isSubmitting,
                maxLines: 4,
                maxLength: LeaveRequestValidator.maxReasonLength,
                decoration: InputDecoration(
                  hintText: isSakit
                      ? 'Contoh: Demam tinggi dan membutuhkan istirahat sesuai anjuran dokter'
                      : 'Contoh: Keperluan keluarga mendesak',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: AppTheme.backgroundLight,
                ),
                validator: LeaveRequestValidator.validateReason,
              ),
            ),
            const SizedBox(height: 14),
            _buildSectionCard(
              title: isSakit
                  ? 'Surat Dokter / Lampiran Pendukung'
                  : 'Lampiran Pendukung (Opsional)',
              icon: Icons.attach_file_rounded,
              child: _buildAttachmentSection(),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                  foregroundColor: AppTheme.surfaceWhite,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _isSubmitting ? null : _handleSubmit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: AppTheme.surfaceWhite,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _isSubmitting ? 'Mengirim Pengajuan...' : 'Kirim Pengajuan',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Format yang diizinkan: PDF, JPG, JPEG, PNG (Maksimal 2 MB).',
          style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
        ),
        const SizedBox(height: 10),
        if (_attachment == null)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: (_isPickingFile || _isSubmitting)
                  ? null
                  : _handlePickAttachment,
              icon: _isPickingFile
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(
                _isPickingFile ? 'Membuka Pemilih File...' : 'Pilih Lampiran',
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.backgroundLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.borderLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.goldLight.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        _attachment!.extension == 'pdf'
                            ? Icons.picture_as_pdf_rounded
                            : Icons.image_outlined,
                        color: AppTheme.primaryNavy,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _attachment!.fileName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryNavy,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_attachment!.extension.toUpperCase()} • ${_attachment!.formattedSize}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: (_isPickingFile || _isSubmitting)
                            ? null
                            : _handlePickAttachment,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                        label: const Text('Ganti'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                          side: const BorderSide(color: AppTheme.errorBorder),
                        ),
                        onPressed: _isSubmitting ? null : _removeAttachment,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 16,
                        ),
                        label: const Text('Hapus'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (_attachmentError != null) ...[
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
              _attachmentError!,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.errorDark,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ],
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
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppTheme.primaryNavy),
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

  Widget _buildErrorBanner(
    String message,
    Map<String, List<String>> fieldErrors,
  ) {
    final extraDetails = fieldErrors.entries
        .expand((e) => e.value)
        .where((line) => line.trim() != message.trim())
        .toList();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.errorBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.errorBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppTheme.errorRed,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.errorDark,
                  ),
                ),
                for (final detail in extraDetails) ...[
                  const SizedBox(height: 4),
                  Text(
                    '• $detail',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.errorDark,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeOptionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  const _TypeOptionButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryNavy : AppTheme.backgroundLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppTheme.primaryNavy : AppTheme.borderLight,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? AppColors.surface : AppColors.textSecondary,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: selected ? AppTheme.surfaceWhite : AppTheme.textDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateFieldTile extends StatelessWidget {
  final String label;
  final String dateText;
  final VoidCallback? onTap;

  const _DateFieldTile({
    required this.label,
    required this.dateText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.backgroundLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.borderLight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: AppTheme.primaryNavy,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    dateText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
