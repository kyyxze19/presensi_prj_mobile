import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/employee_model.dart';
import '../../models/user_model.dart';
import '../../models/work_schedule_model.dart';
import '../../services/admin/admin_calendar_service.dart';
import '../../services/admin/admin_employee_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';

/// Form Tambah / Edit Hari Libur / Override Karyawan khusus Admin
/// (`POST/PUT /api/employee-day-offs`).
///
/// ATURAN BACKEND:
/// - `id_employee` hanya dikirim pada CREATE; pada mode EDIT karyawan ditampilkan
///   read-only/disabled dan tidak dikirim dalam payload UPDATE.
/// - Kombinasi `(id_employee, tanggal)` bersifat unik; HTTP 422 menampilkan pesan
///   aktual dari backend tanpa mengasumsikan seluruh 422 adalah duplikasi.
class EmployeeDayOffFormScreen extends StatefulWidget {
  final UserModel user;
  final EmployeeDayOffModel? existing;
  final AdminCalendarService? calendarService;
  final AdminEmployeeService? employeeService;

  const EmployeeDayOffFormScreen({
    super.key,
    required this.user,
    this.existing,
    this.calendarService,
    this.employeeService,
  });

  bool get isEdit => existing != null;

  @override
  State<EmployeeDayOffFormScreen> createState() =>
      _EmployeeDayOffFormScreenState();
}

class _EmployeeDayOffFormScreenState extends State<EmployeeDayOffFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AdminCalendarService _calendarService;
  late final AdminEmployeeService _employeeService;

  late final TextEditingController _tanggalController;
  late final TextEditingController _alasanController;

  int? _selectedEmployeeId;
  late String _tipeOverride;

  bool _isLoadingEmployees = true;
  String? _employeesWarning;
  List<EmployeeModel> _employees = const [];

  bool _isSubmitting = false;
  String? _submitError;
  Map<String, List<String>> _serverFieldErrors = const {};

  @override
  void initState() {
    super.initState();
    _calendarService = widget.calendarService ?? AdminCalendarService();
    _employeeService = widget.employeeService ?? AdminEmployeeService();

    final item = widget.existing;
    _selectedEmployeeId = item?.idEmployee;
    _tanggalController = TextEditingController(text: item?.tanggal ?? '');
    _alasanController = TextEditingController(text: item?.alasan ?? '');

    final rawType = item?.tipeOverride.trim().toUpperCase() ?? 'OFF';
    _tipeOverride = EmployeeDayOffValidator.validOverrideTypes.contains(rawType)
        ? rawType
        : 'OFF';

    if (widget.user.isAdmin && !widget.isEdit) {
      _loadEmployees();
    } else {
      _isLoadingEmployees = false;
    }
  }

  @override
  void dispose() {
    _tanggalController.dispose();
    _alasanController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    setState(() {
      _isLoadingEmployees = true;
      _employeesWarning = null;
    });

    final res = await _employeeService.fetchEmployees(perPage: 100);
    if (!mounted) return;

    setState(() {
      _employees = res.isSuccess ? res.items : const [];
      _employeesWarning = res.isSuccess
          ? null
          : 'Daftar karyawan gagal dimuat (${res.message}).';
      _isLoadingEmployees = false;
    });
  }

  String? _fieldError(String key) {
    final list = _serverFieldErrors[key];
    return (list != null && list.isNotEmpty) ? list.first : null;
  }

  Future<void> _pickTanggal() async {
    final current = DateTime.tryParse(_tanggalController.text.trim());
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5),
      helpText: 'Pilih Tanggal Override Karyawan',
    );
    if (picked == null || !mounted) return;
    final y = picked.year.toString().padLeft(4, '0');
    final m = picked.month.toString().padLeft(2, '0');
    final d = picked.day.toString().padLeft(2, '0');
    setState(() {
      _tanggalController.text = '$y-$m-$d';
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

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _submitError = null;
      _serverFieldErrors = const {};
    });

    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);

    final res = widget.isEdit
        ? await _calendarService.updateEmployeeDayOff(
            widget.existing!.idDayOff,
            tanggal: _tanggalController.text,
            tipeOverride: _tipeOverride,
            alasan: _alasanController.text,
            includeAlasan: true,
          )
        : await _calendarService.createEmployeeDayOff(
            idEmployee: _selectedEmployeeId!,
            tanggal: _tanggalController.text,
            tipeOverride: _tipeOverride,
            alasan: _alasanController.text,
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
          ? 'Edit Override Karyawan'
          : 'Tambah Override Karyawan',
      subtitle: 'Jadwal OFF / Kerja Khusus • Administrator',
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_isLoadingEmployees)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(color: AppTheme.primaryNavy),
              ),
            if (_employeesWarning != null)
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
                        _employeesWarning!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.warningAmber,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _isLoadingEmployees ? null : _loadEmployees,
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
                    'Detail Override Karyawan',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (widget.isEdit)
                    TextFormField(
                      key: const ValueKey('day_off_employee_readonly_field'),
                      initialValue: widget.existing!.employeeDisplayLabel,
                      enabled: false,
                      decoration: const InputDecoration(
                        labelText: 'Karyawan (Read-Only)',
                        helperText: 'Karyawan tidak dapat diubah saat mengedit jadwal override.',
                        prefixIcon: Icon(Icons.lock_outline_rounded, size: 18),
                      ),
                    )
                  else
                    DropdownButtonFormField<int?>(
                      key: const ValueKey('day_off_employee_dropdown'),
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
                      validator: EmployeeDayOffValidator.validateEmployeeId,
                    ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('day_off_tanggal_field'),
                    controller: _tanggalController,
                    keyboardType: TextInputType.datetime,
                    decoration: InputDecoration(
                      labelText: 'Tanggal (YYYY-MM-DD) *',
                      hintText: 'Contoh: 2026-08-20',
                      errorText: _fieldError('tanggal'),
                      suffixIcon: IconButton(
                        tooltip: 'Pilih Tanggal',
                        icon: const Icon(Icons.calendar_month_outlined),
                        onPressed: _isSubmitting ? null : _pickTanggal,
                      ),
                    ),
                    validator: EmployeeDayOffValidator.validateTanggal,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('day_off_tipe_field'),
                    initialValue: _tipeOverride,
                    decoration: InputDecoration(
                      labelText: 'Tipe Override *',
                      helperText:
                          'OFF: diliburkan khusus • KERJA: tetap masuk khusus.',
                      errorText: _fieldError('tipe_override'),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'OFF',
                        child: Text('OFF (Libur Khusus)'),
                      ),
                      DropdownMenuItem(
                        value: 'KERJA',
                        child: Text('KERJA (Masuk Khusus)'),
                      ),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _tipeOverride = val);
                            }
                          },
                    validator: EmployeeDayOffValidator.validateTipeOverride,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('day_off_alasan_field'),
                    controller: _alasanController,
                    maxLength: EmployeeDayOffValidator.maxAlasanLength,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Alasan (Opsional)',
                      hintText: 'Contoh: Tukar libur shift mingguan...',
                      errorText: _fieldError('alasan'),
                    ),
                    validator: EmployeeDayOffValidator.validateAlasan,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Catatan: Setiap karyawan hanya boleh memiliki 1 jadwal override pada tanggal yang sama.',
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
                key: const ValueKey('day_off_submit_button'),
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
                            : 'Simpan Override'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
