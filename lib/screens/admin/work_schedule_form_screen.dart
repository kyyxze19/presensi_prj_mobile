import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../models/user_model.dart';
import '../../models/work_schedule_model.dart';
import '../../services/admin/admin_schedule_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';

/// Form Tambah / Edit Jadwal Kerja khusus Admin (`POST/PUT /api/work-schedules`).
///
/// Format waktu mengikuti kontrak backend `date_format:H:i:s` (contoh: `08:00:00`).
/// Mendukung jadwal reguler maupun shift (termasuk shift lintas malam).
class WorkScheduleFormScreen extends StatefulWidget {
  final UserModel user;
  final WorkScheduleModel? existing;
  final AdminScheduleService? service;

  const WorkScheduleFormScreen({
    super.key,
    required this.user,
    this.existing,
    this.service,
  });

  bool get isEdit => existing != null;

  @override
  State<WorkScheduleFormScreen> createState() => _WorkScheduleFormScreenState();
}

class _WorkScheduleFormScreenState extends State<WorkScheduleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AdminScheduleService _service;

  late final TextEditingController _namaController;
  late final TextEditingController _jamMasukController;
  late final TextEditingController _jamPulangController;
  late final TextEditingController _toleransiController;

  late String _tipeJadwal;
  late String _statusJadwal;
  late List<String> _selectedDays;

  bool _isSubmitting = false;
  String? _submitError;
  String? _hariKerjaError;
  Map<String, List<String>> _serverFieldErrors = const {};

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AdminScheduleService();
    final item = widget.existing;

    _namaController = TextEditingController(text: item?.namaJadwal ?? '');
    _jamMasukController = TextEditingController(
      text: _normalizeInitialTime(item?.jamMasuk),
    );
    _jamPulangController = TextEditingController(
      text: _normalizeInitialTime(item?.jamPulang),
    );
    _toleransiController = TextEditingController(
      text: item != null ? (item.toleransiMenit ?? 0).toString() : '15',
    );

    final rawType = item?.tipeJadwal.trim().toLowerCase() ?? 'reguler';
    _tipeJadwal = WorkScheduleValidator.validTypes.contains(rawType)
        ? rawType
        : 'reguler';

    final rawStatus = item?.statusJadwal.trim() ?? 'Aktif';
    _statusJadwal = WorkScheduleValidator.validStatuses.contains(rawStatus)
        ? rawStatus
        : 'Aktif';

    if (item != null) {
      _selectedDays = WorkScheduleValidator.validDays
          .where(
            (day) => item.hariKerja.any(
              (d) => d.trim().toLowerCase() == day.toLowerCase(),
            ),
          )
          .toList();
    } else {
      _selectedDays = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat'];
    }
  }

  String _normalizeInitialTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    final trimmed = raw.trim();
    if (WorkScheduleValidator.validateHmsTime(trimmed, fieldLabel: 'Jam') ==
        null) {
      return trimmed;
    }
    final parsed = WorkScheduleValidator.parseHmsToTimeOfDay(trimmed);
    return parsed != null
        ? WorkScheduleValidator.formatTimeOfDayToHms(parsed)
        : trimmed;
  }

  @override
  void dispose() {
    _namaController.dispose();
    _jamMasukController.dispose();
    _jamPulangController.dispose();
    _toleransiController.dispose();
    super.dispose();
  }

  String? _fieldError(String key) {
    final list = _serverFieldErrors[key];
    return (list != null && list.isNotEmpty) ? list.first : null;
  }

  Future<void> _pickTime({
    required TextEditingController controller,
    required String helpText,
    required TimeOfDay fallback,
  }) async {
    final initial =
        WorkScheduleValidator.parseHmsToTimeOfDay(controller.text) ?? fallback;
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: helpText,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      controller.text = WorkScheduleValidator.formatTimeOfDayToHms(picked);
    });
  }

  void _toggleDay(String day, bool selected) {
    setState(() {
      if (selected) {
        if (!_selectedDays.contains(day)) {
          _selectedDays.add(day);
        }
      } else {
        _selectedDays.remove(day);
      }
      // Pertahankan urutan hari standar Senin..Minggu
      _selectedDays = WorkScheduleValidator.validDays
          .where((d) => _selectedDays.contains(d))
          .toList();
      _hariKerjaError = null;
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _submitError = null;
      _hariKerjaError = null;
      _serverFieldErrors = const {};
    });

    final formValid = _formKey.currentState?.validate() ?? false;
    final daysError = WorkScheduleValidator.validateHariKerja(_selectedDays);
    if (daysError != null) {
      setState(() => _hariKerjaError = daysError);
    }
    if (!formValid || daysError != null) return;

    final toleransi = int.parse(_toleransiController.text.trim());

    setState(() => _isSubmitting = true);

    final res = widget.isEdit
        ? await _service.updateWorkSchedule(
            widget.existing!.idSchedule,
            namaJadwal: _namaController.text,
            tipeJadwal: _tipeJadwal,
            jamMasuk: _jamMasukController.text,
            jamPulang: _jamPulangController.text,
            toleransiMenit: toleransi,
            hariKerja: List<String>.from(_selectedDays),
            statusJadwal: _statusJadwal,
          )
        : await _service.createWorkSchedule(
            namaJadwal: _namaController.text,
            tipeJadwal: _tipeJadwal,
            jamMasuk: _jamMasukController.text,
            jamPulang: _jamPulangController.text,
            toleransiMenit: toleransi,
            hariKerja: List<String>.from(_selectedDays),
            statusJadwal: _statusJadwal,
          );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitError = res.message;
        _serverFieldErrors = res.fieldErrors;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final daysErrorText = _hariKerjaError ?? _fieldError('hari_kerja');

    return AdminGuardScaffold(
      user: widget.user,
      title: widget.isEdit ? 'Edit Jadwal Kerja' : 'Tambah Jadwal Kerja',
      subtitle: 'Master Operasional • Administrator',
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_submitError != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 14),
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
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _submitError!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.errorDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surfaceWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Informasi Jadwal Kerja',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('work_schedule_nama_field'),
                    controller: _namaController,
                    maxLength: WorkScheduleValidator.maxNameLength,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Nama Jadwal *',
                      hintText: 'Contoh: Reguler Pagi / Shift Malam',
                      errorText: _fieldError('nama_jadwal'),
                    ),
                    validator: WorkScheduleValidator.validateNamaJadwal,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('work_schedule_tipe_field'),
                    initialValue: _tipeJadwal,
                    decoration: InputDecoration(
                      labelText: 'Tipe Jadwal *',
                      errorText: _fieldError('tipe_jadwal'),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'reguler',
                        child: Text('Reguler'),
                      ),
                      DropdownMenuItem(value: 'shift', child: Text('Shift')),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _tipeJadwal = val);
                            }
                          },
                    validator: WorkScheduleValidator.validateTipeJadwal,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const ValueKey('work_schedule_jam_masuk_field'),
                          controller: _jamMasukController,
                          keyboardType: TextInputType.datetime,
                          decoration: InputDecoration(
                            labelText: 'Jam Masuk *',
                            hintText: '08:00:00',
                            errorText: _fieldError('jam_masuk'),
                            suffixIcon: IconButton(
                              tooltip: 'Pilih Jam Masuk',
                              icon: const Icon(Icons.access_time_rounded),
                              onPressed: _isSubmitting
                                  ? null
                                  : () => _pickTime(
                                      controller: _jamMasukController,
                                      helpText: 'Pilih Jam Masuk',
                                      fallback: const TimeOfDay(
                                        hour: 8,
                                        minute: 0,
                                      ),
                                    ),
                            ),
                          ),
                          validator: (v) =>
                              WorkScheduleValidator.validateHmsTime(
                                v,
                                fieldLabel: 'Jam masuk',
                              ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          key: const ValueKey('work_schedule_jam_pulang_field'),
                          controller: _jamPulangController,
                          keyboardType: TextInputType.datetime,
                          decoration: InputDecoration(
                            labelText: 'Jam Pulang *',
                            hintText: '17:00:00',
                            errorText: _fieldError('jam_pulang'),
                            suffixIcon: IconButton(
                              tooltip: 'Pilih Jam Pulang',
                              icon: const Icon(Icons.access_time_rounded),
                              onPressed: _isSubmitting
                                  ? null
                                  : () => _pickTime(
                                      controller: _jamPulangController,
                                      helpText: 'Pilih Jam Pulang',
                                      fallback: const TimeOfDay(
                                        hour: 17,
                                        minute: 0,
                                      ),
                                    ),
                            ),
                          ),
                          validator: (v) =>
                              WorkScheduleValidator.validateHmsTime(
                                v,
                                fieldLabel: 'Jam pulang',
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Format waktu HH:mm:ss (24 jam). Gunakan ikon jam untuk memilih waktu otomatis.',
                    style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('work_schedule_toleransi_field'),
                    controller: _toleransiController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Toleransi Keterlambatan (Menit) *',
                      hintText: '0 - 180',
                      helperText: 'Rentang valid: 0 sampai 180 menit',
                      errorText: _fieldError('toleransi_menit'),
                    ),
                    validator: WorkScheduleValidator.validateToleransiMenit,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Hari Kerja *',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: WorkScheduleValidator.validDays.map((day) {
                      final isSelected = _selectedDays.contains(day);
                      return FilterChip(
                        key: ValueKey('work_schedule_day_$day'),
                        label: Text(day, style: const TextStyle(fontSize: 12)),
                        selected: isSelected,
                        onSelected: _isSubmitting
                            ? null
                            : (selected) => _toggleDay(day, selected),
                      );
                    }).toList(),
                  ),
                  if (daysErrorText != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      daysErrorText,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.errorRed,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('work_schedule_status_field'),
                    initialValue: _statusJadwal,
                    decoration: InputDecoration(
                      labelText: 'Status Jadwal *',
                      errorText: _fieldError('status_jadwal'),
                    ),
                    items: WorkScheduleValidator.validStatuses
                        .map(
                          (status) => DropdownMenuItem(
                            value: status,
                            child: Text(status),
                          ),
                        )
                        .toList(),
                    onChanged: _isSubmitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _statusJadwal = val);
                            }
                          },
                    validator: WorkScheduleValidator.validateStatus,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                key: const ValueKey('work_schedule_submit_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                ),
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.surfaceWhite,
                        ),
                      )
                    : const Icon(Icons.save_rounded),
                label: Text(
                  _isSubmitting
                      ? 'Menyimpan...'
                      : (widget.isEdit ? 'Simpan Perubahan' : 'Simpan Jadwal'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
