import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/department_model.dart';
import '../../models/holiday_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_calendar_service.dart';
import '../../services/admin/admin_organization_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';

/// Form Tambah / Edit Hari Libur khusus Admin (`POST/PUT /api/holidays`).
///
/// Mengintegrasikan dropdown Departemen (`AdminOrganizationService`) yang hanya
/// aktif & wajib dipilih ketika `berlaku_untuk == 'departemen'`.
class HolidayFormScreen extends StatefulWidget {
  final UserModel user;
  final HolidayModel? existing;
  final AdminCalendarService? calendarService;
  final AdminOrganizationService? organizationService;

  const HolidayFormScreen({
    super.key,
    required this.user,
    this.existing,
    this.calendarService,
    this.organizationService,
  });

  bool get isEdit => existing != null;

  @override
  State<HolidayFormScreen> createState() => _HolidayFormScreenState();
}

class _HolidayFormScreenState extends State<HolidayFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AdminCalendarService _calendarService;
  late final AdminOrganizationService _organizationService;

  late final TextEditingController _tanggalController;
  late final TextEditingController _namaController;
  late final TextEditingController _keteranganController;

  late String _jenisLibur;
  late String _berlakuUntuk;
  int? _selectedDepartmentId;
  late String _statusLibur;

  bool _isLoadingDepartments = true;
  String? _departmentsWarning;
  List<DepartmentModel> _departments = const [];

  bool _isSubmitting = false;
  String? _submitError;
  Map<String, List<String>> _serverFieldErrors = const {};

  bool get _isDepartmentScope => _berlakuUntuk == 'departemen';

  @override
  void initState() {
    super.initState();
    _calendarService = widget.calendarService ?? AdminCalendarService();
    _organizationService =
        widget.organizationService ?? AdminOrganizationService();

    final item = widget.existing;
    _tanggalController = TextEditingController(text: item?.tanggal ?? '');
    _namaController = TextEditingController(text: item?.namaLibur ?? '');
    _keteranganController = TextEditingController(text: item?.keterangan ?? '');

    final rawType = item?.jenisLibur?.trim() ?? 'Nasional';
    _jenisLibur = HolidayValidator.validTypes.contains(rawType)
        ? rawType
        : 'Nasional';

    final rawScope = item?.berlakuUntuk?.trim().toLowerCase() ?? 'reguler';
    _berlakuUntuk = HolidayValidator.validScopes.contains(rawScope)
        ? rawScope
        : 'reguler';

    _selectedDepartmentId = _isDepartmentScope ? item?.idDepartment : null;

    final rawStatus = item?.statusLibur.trim() ?? 'Aktif';
    _statusLibur = HolidayValidator.validStatuses.contains(rawStatus)
        ? rawStatus
        : 'Aktif';

    if (widget.user.isAdmin) {
      _loadDepartments();
    } else {
      _isLoadingDepartments = false;
    }
  }

  @override
  void dispose() {
    _tanggalController.dispose();
    _namaController.dispose();
    _keteranganController.dispose();
    super.dispose();
  }

  Future<void> _loadDepartments() async {
    setState(() {
      _isLoadingDepartments = true;
      _departmentsWarning = null;
    });

    final res = await _organizationService.fetchDepartments(perPage: 100);
    if (!mounted) return;

    setState(() {
      _departments = res.isSuccess ? res.items : const [];
      _departmentsWarning = res.isSuccess
          ? null
          : 'Daftar departemen gagal dimuat (${res.message}).';
      _isLoadingDepartments = false;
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
      firstDate: DateTime(HolidayValidator.minYear),
      lastDate: DateTime(HolidayValidator.maxYear, 12, 31),
      helpText: 'Pilih Tanggal Hari Libur',
    );
    if (picked == null || !mounted) return;
    final y = picked.year.toString().padLeft(4, '0');
    final m = picked.month.toString().padLeft(2, '0');
    final d = picked.day.toString().padLeft(2, '0');
    setState(() {
      _tanggalController.text = '$y-$m-$d';
    });
  }

  List<DropdownMenuItem<int?>> _buildDepartmentItems() {
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(
        value: null,
        child: Text('— Pilih Departemen —'),
      ),
    ];

    final seenIds = <int>{};
    for (final d in _departments) {
      seenIds.add(d.idDepartment);
      items.add(
        DropdownMenuItem<int?>(
          value: d.idDepartment,
          child: Text(d.namaDepartemen, overflow: TextOverflow.ellipsis),
        ),
      );
    }

    if (_selectedDepartmentId != null &&
        !seenIds.contains(_selectedDepartmentId)) {
      items.add(
        DropdownMenuItem<int?>(
          value: _selectedDepartmentId,
          child: Text(
            widget.existing?.departmentName ??
                'Departemen #$_selectedDepartmentId',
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

    final targetDepartmentId = _isDepartmentScope
        ? _selectedDepartmentId
        : null;

    setState(() => _isSubmitting = true);

    final res = widget.isEdit
        ? await _calendarService.updateHoliday(
            widget.existing!.idHoliday,
            tanggal: _tanggalController.text,
            namaLibur: _namaController.text,
            jenisLibur: _jenisLibur,
            berlakuUntuk: _berlakuUntuk,
            idDepartment: targetDepartmentId,
            includeIdDepartment: true,
            statusLibur: _statusLibur,
            keterangan: _keteranganController.text,
            includeKeterangan: true,
          )
        : await _calendarService.createHoliday(
            tanggal: _tanggalController.text,
            namaLibur: _namaController.text,
            jenisLibur: _jenisLibur,
            berlakuUntuk: _berlakuUntuk,
            idDepartment: targetDepartmentId,
            statusLibur: _statusLibur,
            keterangan: _keteranganController.text,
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
      title: widget.isEdit ? 'Edit Hari Libur' : 'Tambah Hari Libur',
      subtitle: 'Kalender Perusahaan • Administrator',
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_isLoadingDepartments)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(color: AppTheme.primaryNavy),
              ),
            if (_departmentsWarning != null)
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
                        _departmentsWarning!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.warningAmber,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _isLoadingDepartments
                          ? null
                          : _loadDepartments,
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
                    'Informasi Hari Libur',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('holiday_tanggal_field'),
                    controller: _tanggalController,
                    keyboardType: TextInputType.datetime,
                    decoration: InputDecoration(
                      labelText: 'Tanggal (YYYY-MM-DD) *',
                      hintText: 'Contoh: 2026-08-17',
                      errorText: _fieldError('tanggal'),
                      suffixIcon: IconButton(
                        tooltip: 'Pilih Tanggal',
                        icon: const Icon(Icons.calendar_month_outlined),
                        onPressed: _isSubmitting ? null : _pickTanggal,
                      ),
                    ),
                    validator: HolidayValidator.validateTanggal,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('holiday_nama_field'),
                    controller: _namaController,
                    maxLength: HolidayValidator.maxNameLength,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Nama Hari Libur *',
                      hintText: 'Contoh: Hari Kemerdekaan RI',
                      errorText: _fieldError('nama_libur'),
                    ),
                    validator: HolidayValidator.validateNamaLibur,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('holiday_jenis_field'),
                    initialValue: _jenisLibur,
                    decoration: InputDecoration(
                      labelText: 'Jenis Libur *',
                      errorText: _fieldError('jenis_libur'),
                    ),
                    items: HolidayValidator.validTypes
                        .map(
                          (type) =>
                              DropdownMenuItem(value: type, child: Text(type)),
                        )
                        .toList(),
                    onChanged: _isSubmitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _jenisLibur = val);
                            }
                          },
                    validator: HolidayValidator.validateJenisLibur,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('holiday_scope_field'),
                    initialValue: _berlakuUntuk,
                    decoration: InputDecoration(
                      labelText: 'Berlaku Untuk *',
                      errorText: _fieldError('berlaku_untuk'),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'reguler',
                        child: Text('Jadwal Reguler (reguler)'),
                      ),
                      DropdownMenuItem(
                        value: 'semua',
                        child: Text('Semua Karyawan (semua)'),
                      ),
                      DropdownMenuItem(
                        value: 'departemen',
                        child: Text('Departemen Tertentu (departemen)'),
                      ),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (val) {
                            if (val == null) return;
                            setState(() {
                              _berlakuUntuk = val;
                              if (val != 'departemen') {
                                _selectedDepartmentId = null;
                              }
                            });
                          },
                    validator: HolidayValidator.validateBerlakuUntuk,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int?>(
                    key: const ValueKey('holiday_department_field'),
                    initialValue: _isDepartmentScope
                        ? _selectedDepartmentId
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: _isDepartmentScope
                          ? 'Departemen *'
                          : 'Departemen (Tidak Aktif)',
                      helperText: _isDepartmentScope
                          ? 'Wajib dipilih untuk cakupan departemen.'
                          : 'Hanya aktif jika "Berlaku Untuk" bernilai departemen.',
                      errorText: _fieldError('id_department'),
                    ),
                    items: _buildDepartmentItems(),
                    onChanged: (!_isDepartmentScope || _isSubmitting)
                        ? null
                        : (val) => setState(() => _selectedDepartmentId = val),
                    validator: (val) =>
                        HolidayValidator.validateDepartmentForScope(
                          berlakuUntuk: _berlakuUntuk,
                          idDepartment: _isDepartmentScope ? val : null,
                        ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('holiday_status_field'),
                    initialValue: _statusLibur,
                    decoration: InputDecoration(
                      labelText: 'Status Libur *',
                      errorText: _fieldError('status_libur'),
                    ),
                    items: HolidayValidator.validStatuses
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
                              setState(() => _statusLibur = val);
                            }
                          },
                    validator: HolidayValidator.validateStatus,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('holiday_keterangan_field'),
                    controller: _keteranganController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Keterangan (Opsional)',
                      hintText: 'Catatan tambahan mengenai hari libur...',
                      errorText: _fieldError('keterangan'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                key: const ValueKey('holiday_submit_button'),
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
                            : 'Simpan Hari Libur'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
