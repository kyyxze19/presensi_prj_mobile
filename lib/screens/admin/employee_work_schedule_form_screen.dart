import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/employee_model.dart';
import '../../models/employee_work_schedule_model.dart';
import '../../models/user_model.dart';
import '../../models/work_schedule_model.dart';
import '../../services/admin/admin_employee_service.dart';
import '../../services/admin/admin_schedule_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';

/// Form Tambah / Edit Penempatan Jadwal Karyawan khusus Admin
/// (`POST/PUT /api/employee-work-schedules`).
///
/// ATURAN BACKEND:
/// - `id_employee` hanya dikirim saat CREATE; pada mode EDIT karyawan ditampilkan
///   read-only/disabled dan tidak dikirim dalam payload UPDATE.
/// - Validasi anti-overlap rentang tanggal per karyawan dari backend (HTTP 422)
///   ditampilkan secara jelas.
class EmployeeWorkScheduleFormScreen extends StatefulWidget {
  final UserModel user;
  final EmployeeWorkScheduleModel? existing;
  final AdminScheduleService? scheduleService;
  final AdminEmployeeService? employeeService;

  const EmployeeWorkScheduleFormScreen({
    super.key,
    required this.user,
    this.existing,
    this.scheduleService,
    this.employeeService,
  });

  bool get isEdit => existing != null;

  @override
  State<EmployeeWorkScheduleFormScreen> createState() =>
      _EmployeeWorkScheduleFormScreenState();
}

class _EmployeeWorkScheduleFormScreenState
    extends State<EmployeeWorkScheduleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AdminScheduleService _scheduleService;
  late final AdminEmployeeService _employeeService;

  late final TextEditingController _berlakuMulaiController;
  late final TextEditingController _berlakuSampaiController;

  int? _selectedEmployeeId;
  int? _selectedScheduleId;

  bool _isLoadingOptions = true;
  String? _optionsWarning;
  List<EmployeeModel> _employees = const [];
  List<WorkScheduleModel> _schedules = const [];

  bool _isSubmitting = false;
  String? _submitError;
  Map<String, List<String>> _serverFieldErrors = const {};

  @override
  void initState() {
    super.initState();
    _scheduleService = widget.scheduleService ?? AdminScheduleService();
    _employeeService = widget.employeeService ?? AdminEmployeeService();

    final item = widget.existing;
    _selectedEmployeeId = item?.idEmployee;
    _selectedScheduleId = item?.idSchedule;
    _berlakuMulaiController = TextEditingController(
      text: item != null && item.berlakuMulai != '-' ? item.berlakuMulai : '',
    );
    _berlakuSampaiController = TextEditingController(
      text: item?.berlakuSampai ?? '',
    );

    if (widget.user.isAdmin) {
      _loadOptions();
    } else {
      _isLoadingOptions = false;
    }
  }

  @override
  void dispose() {
    _berlakuMulaiController.dispose();
    _berlakuSampaiController.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    setState(() {
      _isLoadingOptions = true;
      _optionsWarning = null;
    });

    final warnings = <String>[];
    List<EmployeeModel> loadedEmployees = const [];
    if (!widget.isEdit) {
      final empRes = await _employeeService.fetchEmployees(perPage: 100);
      if (empRes.isSuccess) {
        loadedEmployees = empRes.items;
      } else {
        warnings.add('Daftar karyawan gagal dimuat (${empRes.message}).');
      }
    }

    final schedRes = await _scheduleService.fetchWorkSchedules(perPage: 100);
    if (!mounted) return;

    if (!schedRes.isSuccess) {
      warnings.add('Daftar jadwal kerja gagal dimuat (${schedRes.message}).');
    }

    setState(() {
      _employees = loadedEmployees;
      _schedules = schedRes.isSuccess ? schedRes.items : const [];
      _optionsWarning = warnings.isEmpty ? null : warnings.join(' ');
      _isLoadingOptions = false;
    });
  }

  String? _fieldError(String key) {
    final list = _serverFieldErrors[key];
    return (list != null && list.isNotEmpty) ? list.first : null;
  }

  Future<void> _pickDate({
    required TextEditingController controller,
    required String helpText,
  }) async {
    final current = DateTime.tryParse(controller.text.trim());
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5),
      helpText: helpText,
    );
    if (picked == null || !mounted) return;
    final y = picked.year.toString().padLeft(4, '0');
    final m = picked.month.toString().padLeft(2, '0');
    final d = picked.day.toString().padLeft(2, '0');
    setState(() {
      controller.text = '$y-$m-$d';
    });
  }

  List<DropdownMenuItem<int?>> _buildEmployeeItems() {
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(
        value: null,
        child: Text('— Pilih Karyawan —'),
      ),
    ];

    final seenIds = <int>{};
    for (final emp in _employees) {
      seenIds.add(emp.idEmployee);
      items.add(
        DropdownMenuItem<int?>(
          value: emp.idEmployee,
          child: Text(emp.displayLabel, overflow: TextOverflow.ellipsis),
        ),
      );
    }

    if (_selectedEmployeeId != null && !seenIds.contains(_selectedEmployeeId)) {
      items.add(
        DropdownMenuItem<int?>(
          value: _selectedEmployeeId,
          child: Text(
            widget.existing?.employeeDisplayLabel ??
                'Karyawan #$_selectedEmployeeId',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    return items;
  }

  List<DropdownMenuItem<int?>> _buildScheduleItems() {
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(
        value: null,
        child: Text('— Pilih Jadwal Kerja —'),
      ),
    ];

    final seenIds = <int>{};
    for (final s in _schedules) {
      seenIds.add(s.idSchedule);
      final suffix = s.isActive ? '' : ' [Nonaktif]';
      items.add(
        DropdownMenuItem<int?>(
          value: s.idSchedule,
          child: Text(
            '${s.namaJadwal} (${s.formattedJamKerja})$suffix',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }

    if (_selectedScheduleId != null && !seenIds.contains(_selectedScheduleId)) {
      items.add(
        DropdownMenuItem<int?>(
          value: _selectedScheduleId,
          child: Text(
            widget.existing?.scheduleDisplayName ??
                'Jadwal #$_selectedScheduleId',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    return items;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _submitError = null;
      _serverFieldErrors = const {};
    });

    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);

    final res = widget.isEdit
        ? await _scheduleService.updateEmployeeWorkSchedule(
            widget.existing!.id,
            idSchedule: _selectedScheduleId,
            berlakuMulai: _berlakuMulaiController.text,
            berlakuSampai: _berlakuSampaiController.text,
            includeBerlakuSampai: true,
          )
        : await _scheduleService.createEmployeeWorkSchedule(
            idEmployee: _selectedEmployeeId!,
            idSchedule: _selectedScheduleId!,
            berlakuMulai: _berlakuMulaiController.text,
            berlakuSampai: _berlakuSampaiController.text,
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
    return AdminGuardScaffold(
      user: widget.user,
      title: widget.isEdit
          ? 'Edit Penempatan Jadwal'
          : 'Tambah Penempatan Jadwal',
      subtitle: 'Penugasan Jadwal Karyawan • Administrator',
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_isLoadingOptions)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(color: AppTheme.primaryNavy),
              ),
            if (_optionsWarning != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppTheme.warningAmber,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _optionsWarning!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.warningAmber,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _isLoadingOptions ? null : _loadOptions,
                      child: const Text('Muat Ulang'),
                    ),
                  ],
                ),
              ),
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
                    'Detail Penempatan Jadwal',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (widget.isEdit)
                    TextFormField(
                      key: const ValueKey('ews_employee_readonly_field'),
                      initialValue: widget.existing!.employeeDisplayLabel,
                      enabled: false,
                      decoration: const InputDecoration(
                        labelText: 'Karyawan (Read-Only)',
                        helperText: 'Karyawan tidak dapat diubah saat mengedit penempatan jadwal.',
                        prefixIcon: Icon(Icons.lock_outline_rounded, size: 18),
                      ),
                    )
                  else
                    DropdownButtonFormField<int?>(
                      key: const ValueKey('ews_employee_dropdown'),
                      initialValue: _selectedEmployeeId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Karyawan *',
                        errorText: _fieldError('id_employee'),
                      ),
                      items: _buildEmployeeItems(),
                      onChanged: _isSubmitting
                          ? null
                          : (val) => setState(() => _selectedEmployeeId = val),
                      validator:
                          EmployeeWorkScheduleValidator.validateEmployeeId,
                    ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int?>(
                    key: const ValueKey('ews_schedule_dropdown'),
                    initialValue: _selectedScheduleId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Jadwal Kerja *',
                      errorText: _fieldError('id_schedule'),
                    ),
                    items: _buildScheduleItems(),
                    onChanged: _isSubmitting
                        ? null
                        : (val) => setState(() => _selectedScheduleId = val),
                    validator: EmployeeWorkScheduleValidator.validateScheduleId,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('ews_berlaku_mulai_field'),
                    controller: _berlakuMulaiController,
                    keyboardType: TextInputType.datetime,
                    decoration: InputDecoration(
                      labelText: 'Berlaku Mulai (YYYY-MM-DD) *',
                      hintText: 'Contoh: 2026-01-01',
                      errorText: _fieldError('berlaku_mulai'),
                      suffixIcon: IconButton(
                        tooltip: 'Pilih Tanggal Mulai',
                        icon: const Icon(Icons.calendar_month_outlined),
                        onPressed: _isSubmitting
                            ? null
                            : () => _pickDate(
                                controller: _berlakuMulaiController,
                                helpText: 'Pilih Tanggal Berlaku Mulai',
                              ),
                      ),
                    ),
                    validator:
                        EmployeeWorkScheduleValidator.validateBerlakuMulai,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('ews_berlaku_sampai_field'),
                    controller: _berlakuSampaiController,
                    keyboardType: TextInputType.datetime,
                    decoration: InputDecoration(
                      labelText: 'Berlaku Sampai (Opsional)',
                      hintText: 'Kosongkan jika berlaku seterusnya',
                      helperText: 'Jika diisi, tanggal harus sama atau lebih besar dari berlaku mulai.',
                      errorText: _fieldError('berlaku_sampai'),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_berlakuSampaiController.text.isNotEmpty)
                            IconButton(
                              tooltip: 'Hapus Tanggal Sampai',
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: _isSubmitting
                                  ? null
                                  : () => setState(
                                      () => _berlakuSampaiController.clear(),
                                    ),
                            ),
                          IconButton(
                            tooltip: 'Pilih Tanggal Sampai',
                            icon: const Icon(Icons.calendar_month_outlined),
                            onPressed: _isSubmitting
                                ? null
                                : () => _pickDate(
                                    controller: _berlakuSampaiController,
                                    helpText: 'Pilih Tanggal Berlaku Sampai',
                                  ),
                          ),
                        ],
                      ),
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (val) =>
                        EmployeeWorkScheduleValidator.validateBerlakuSampai(
                          berlakuMulai: _berlakuMulaiController.text,
                          berlakuSampai: val,
                        ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Catatan: Backend menerapkan validasi anti-overlap rentang tanggal per karyawan.',
                    style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                key: const ValueKey('ews_submit_button'),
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
                      : (widget.isEdit
                            ? 'Simpan Perubahan'
                            : 'Simpan Penempatan'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
