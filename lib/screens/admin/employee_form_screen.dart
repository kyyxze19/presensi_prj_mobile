import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/department_model.dart';
import '../../models/employee_model.dart';
import '../../models/position_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_employee_service.dart';
import '../../services/admin/admin_organization_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';

/// Form Tambah / Edit Karyawan khusus Admin (`POST/PUT /api/employees`).
///
/// Mengintegrasikan dropdown Departemen (`id_department`) & Jabatan (`id_position`)
/// melalui `AdminOrganizationService`, serta menjaga konsistensi `unit_kerja`
/// terhadap mekanisme auto-sinkronisasi backend.
class EmployeeFormScreen extends StatefulWidget {
  final UserModel user;
  final EmployeeModel? existing;
  final AdminEmployeeService? employeeService;
  final AdminOrganizationService? organizationService;

  const EmployeeFormScreen({
    super.key,
    required this.user,
    this.existing,
    this.employeeService,
    this.organizationService,
  });

  bool get isEdit => existing != null;

  @override
  State<EmployeeFormScreen> createState() => _EmployeeFormScreenState();
}

class _EmployeeFormScreenState extends State<EmployeeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AdminEmployeeService _employeeService;
  late final AdminOrganizationService _organizationService;

  late final TextEditingController _codeController;
  late final TextEditingController _namaController;
  late final TextEditingController _phoneController;
  late final TextEditingController _alamatController;
  late final TextEditingController _unitKerjaController;
  late final TextEditingController _tanggalMasukController;

  String? _jenisKelamin;
  int? _selectedDepartmentId;
  int? _selectedPositionId;
  late String _statusKaryawan;

  bool _isLoadingOptions = true;
  String? _optionsWarning;
  List<DepartmentModel> _departments = const [];
  List<PositionModel> _positions = const [];

  bool _isSubmitting = false;
  String? _submitError;
  Map<String, List<String>> _serverFieldErrors = const {};

  @override
  void initState() {
    super.initState();
    _employeeService = widget.employeeService ?? AdminEmployeeService();
    _organizationService =
        widget.organizationService ?? AdminOrganizationService();

    final e = widget.existing;
    _codeController = TextEditingController(text: e?.employeeCode ?? '');
    _namaController = TextEditingController(text: e?.namaKaryawan ?? '');
    _phoneController = TextEditingController(text: e?.noTelepon ?? '');
    _alamatController = TextEditingController(text: e?.alamat ?? '');
    _unitKerjaController = TextEditingController(text: e?.unitKerja ?? '');
    _tanggalMasukController = TextEditingController(
      text: e?.tanggalMasuk ?? '',
    );

    _jenisKelamin = EmployeeValidator.validGenders.contains(e?.jenisKelamin)
        ? e!.jenisKelamin
        : null;
    _selectedDepartmentId = e?.idDepartment;
    _selectedPositionId = e?.idPosition;
    _statusKaryawan =
        EmployeeValidator.validStatuses.contains(e?.statusKaryawan)
        ? e!.statusKaryawan!
        : 'Aktif';

    if (widget.user.isAdmin) {
      _loadOptions();
    } else {
      _isLoadingOptions = false;
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _namaController.dispose();
    _phoneController.dispose();
    _alamatController.dispose();
    _unitKerjaController.dispose();
    _tanggalMasukController.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    setState(() {
      _isLoadingOptions = true;
      _optionsWarning = null;
    });

    final deptRes = await _organizationService.fetchDepartments(perPage: 100);
    final posRes = await _organizationService.fetchPositions(perPage: 100);

    if (!mounted) return;

    final warnings = <String>[];
    if (!deptRes.isSuccess) {
      warnings.add('Daftar departemen gagal dimuat (${deptRes.message}).');
    }
    if (!posRes.isSuccess) {
      warnings.add('Daftar jabatan gagal dimuat (${posRes.message}).');
    }

    setState(() {
      _departments = deptRes.isSuccess ? deptRes.items : const [];
      _positions = posRes.isSuccess ? posRes.items : const [];
      _optionsWarning = warnings.isEmpty ? null : warnings.join(' ');
      _isLoadingOptions = false;
    });
  }

  String? _fieldError(String key) {
    final list = _serverFieldErrors[key];
    return (list != null && list.isNotEmpty) ? list.first : null;
  }

  DepartmentModel? get _selectedDepartment {
    if (_selectedDepartmentId == null) return null;
    for (final d in _departments) {
      if (d.idDepartment == _selectedDepartmentId) return d;
    }
    return null;
  }

  String? get _selectedDepartmentDisplayName {
    final found = _selectedDepartment;
    if (found != null) return found.namaDepartemen;
    if (_selectedDepartmentId != null &&
        _selectedDepartmentId == widget.existing?.idDepartment) {
      return widget.existing?.departmentName ??
          'Departemen #$_selectedDepartmentId';
    }
    return null;
  }

  Future<void> _pickTanggalMasuk() async {
    final current = DateTime.tryParse(_tanggalMasukController.text.trim());
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(1990),
      lastDate: DateTime(now.year + 5),
      helpText: 'Pilih Tanggal Masuk Karyawan',
    );
    if (picked == null || !mounted) return;
    final y = picked.year.toString().padLeft(4, '0');
    final m = picked.month.toString().padLeft(2, '0');
    final d = picked.day.toString().padLeft(2, '0');
    setState(() {
      _tanggalMasukController.text = '$y-$m-$d';
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _submitError = null;
      _serverFieldErrors = const {};
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() => _isSubmitting = true);

    final res = widget.isEdit
        ? await _employeeService.updateEmployee(
            widget.existing!.idEmployee,
            employeeCode: _codeController.text,
            namaKaryawan: _namaController.text,
            jenisKelamin: _jenisKelamin,
            includeJenisKelamin: true,
            alamat: _alamatController.text,
            includeAlamat: true,
            noTelepon: _phoneController.text,
            includeNoTelepon: true,
            idDepartment: _selectedDepartmentId,
            includeIdDepartment: true,
            idPosition: _selectedPositionId,
            includeIdPosition: true,
            unitKerja: _selectedDepartmentId == null
                ? _unitKerjaController.text
                : null,
            includeUnitKerja: _selectedDepartmentId == null,
            tanggalMasuk: _tanggalMasukController.text,
            includeTanggalMasuk: true,
            statusKaryawan: _statusKaryawan,
          )
        : await _employeeService.createEmployee(
            employeeCode: _codeController.text,
            namaKaryawan: _namaController.text,
            jenisKelamin: _jenisKelamin,
            alamat: _alamatController.text,
            noTelepon: _phoneController.text,
            idDepartment: _selectedDepartmentId,
            idPosition: _selectedPositionId,
            unitKerja: _selectedDepartmentId == null
                ? _unitKerjaController.text
                : null,
            tanggalMasuk: _tanggalMasukController.text,
            statusKaryawan: _statusKaryawan,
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

  List<DropdownMenuItem<int?>> _buildDepartmentItems() {
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(
        value: null,
        child: Text('— Tidak dipilih —'),
      ),
    ];

    final ids = <int>{};
    for (final d in _departments) {
      ids.add(d.idDepartment);
      items.add(
        DropdownMenuItem<int?>(
          value: d.idDepartment,
          child: Text(
            d.isActive ? d.namaDepartemen : '${d.namaDepartemen} (Nonaktif)',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }

    if (_selectedDepartmentId != null && !ids.contains(_selectedDepartmentId)) {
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

  List<DropdownMenuItem<int?>> _buildPositionItems() {
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(
        value: null,
        child: Text('— Tidak dipilih —'),
      ),
    ];

    final ids = <int>{};
    for (final p in _positions) {
      ids.add(p.idPosition);
      items.add(
        DropdownMenuItem<int?>(
          value: p.idPosition,
          child: Text(
            p.isActive ? p.namaJabatan : '${p.namaJabatan} (Nonaktif)',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }

    if (_selectedPositionId != null && !ids.contains(_selectedPositionId)) {
      items.add(
        DropdownMenuItem<int?>(
          value: _selectedPositionId,
          child: Text(
            widget.existing?.positionName ?? 'Jabatan #$_selectedPositionId',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }

    return items;
  }

  @override
  Widget build(BuildContext context) {
    final syncedDeptName = _selectedDepartmentDisplayName;

    return AdminGuardScaffold(
      user: widget.user,
      title: widget.isEdit ? 'Edit Karyawan' : 'Tambah Karyawan',
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_submitError != null) ...[
              Container(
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
                      size: 18,
                      color: AppTheme.errorRed,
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
              const SizedBox(height: 12),
            ],
            if (_optionsWarning != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: Text(
                  _optionsWarning!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.warningAmber,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _buildSectionCard(
              title: 'Identitas Karyawan',
              children: [
                TextFormField(
                  controller: _codeController,
                  maxLength: EmployeeValidator.maxCodeLength,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Kode Karyawan (NIK) *',
                    hintText: 'Contoh: PRJ-001',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('employee_code'),
                  ),
                  validator: EmployeeValidator.validateEmployeeCode,
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _namaController,
                  maxLength: EmployeeValidator.maxNameLength,
                  decoration: InputDecoration(
                    labelText: 'Nama Karyawan *',
                    hintText: 'Contoh: Budi Santoso',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('nama_karyawan'),
                  ),
                  validator: EmployeeValidator.validateNamaKaryawan,
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _jenisKelamin,
                  decoration: InputDecoration(
                    labelText: 'Jenis Kelamin (Opsional)',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('jenis_kelamin'),
                  ),
                  items: const [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text('— Tidak dipilih —'),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'L',
                      child: Text('Laki-laki (L)'),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'P',
                      child: Text('Perempuan (P)'),
                    ),
                  ],
                  onChanged: _isSubmitting
                      ? null
                      : (v) => setState(() => _jenisKelamin = v),
                  validator: EmployeeValidator.validateJenisKelamin,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  maxLength: EmployeeValidator.maxPhoneLength,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'No. Telepon (Opsional)',
                    hintText: 'Contoh: 081234567890',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('no_telepon'),
                  ),
                  validator: EmployeeValidator.validateNoTelepon,
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _alamatController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Alamat (Opsional)',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('alamat'),
                  ),
                  enabled: !_isSubmitting,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildSectionCard(
              title: 'Organisasi & Kepegawaian',
              children: [
                if (_isLoadingOptions)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: LinearProgressIndicator(color: AppTheme.primaryNavy),
                  ),
                DropdownButtonFormField<int?>(
                  initialValue: _selectedDepartmentId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Departemen (Opsional)',
                    helperText: !_isLoadingOptions && _departments.isEmpty
                        ? 'Belum ada data departemen tersedia.'
                        : null,
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('id_department'),
                  ),
                  items: _buildDepartmentItems(),
                  onChanged: _isSubmitting
                      ? null
                      : (v) => setState(() => _selectedDepartmentId = v),
                ),
                const SizedBox(height: 12),
                if (syncedDeptName != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.infoBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.infoBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.sync_rounded,
                          size: 16,
                          color: AppTheme.infoBlue,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Unit Kerja otomatis disinkronkan dengan departemen terpilih: $syncedDeptName',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.primaryNavy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  TextFormField(
                    controller: _unitKerjaController,
                    maxLength: EmployeeValidator.maxUnitKerjaLength,
                    decoration: InputDecoration(
                      labelText: 'Unit Kerja Manual (Opsional)',
                      hintText: 'Diisi bila departemen tidak dipilih',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('unit_kerja'),
                    ),
                    validator: EmployeeValidator.validateUnitKerja,
                    enabled: !_isSubmitting,
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: _selectedPositionId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Jabatan (Opsional)',
                    helperText: !_isLoadingOptions && _positions.isEmpty
                        ? 'Belum ada data jabatan tersedia.'
                        : null,
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('id_position'),
                  ),
                  items: _buildPositionItems(),
                  onChanged: _isSubmitting
                      ? null
                      : (v) => setState(() => _selectedPositionId = v),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _tanggalMasukController,
                  readOnly: true,
                  onTap: _isSubmitting ? null : _pickTanggalMasuk,
                  decoration: InputDecoration(
                    labelText: 'Tanggal Masuk (YYYY-MM-DD, Opsional)',
                    hintText: 'Pilih tanggal masuk',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('tanggal_masuk'),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_tanggalMasukController.text.isNotEmpty)
                          IconButton(
                            tooltip: 'Kosongkan tanggal',
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: _isSubmitting
                                ? null
                                : () => setState(
                                    () => _tanggalMasukController.clear(),
                                  ),
                          ),
                        IconButton(
                          tooltip: 'Pilih tanggal',
                          icon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 18,
                          ),
                          onPressed: _isSubmitting ? null : _pickTanggalMasuk,
                        ),
                      ],
                    ),
                  ),
                  validator: EmployeeValidator.validateTanggalMasuk,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _statusKaryawan,
                  decoration: InputDecoration(
                    labelText: 'Status Karyawan',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('status_karyawan'),
                  ),
                  items: EmployeeValidator.validStatuses
                      .map(
                        (s) =>
                            DropdownMenuItem<String>(value: s, child: Text(s)),
                      )
                      .toList(),
                  onChanged: _isSubmitting
                      ? null
                      : (v) {
                          if (v != null) setState(() => _statusKaryawan = v);
                        },
                  validator: EmployeeValidator.validateStatus,
                ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
                minimumSize: const Size.fromHeight(48),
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
                  : const Icon(Icons.save_outlined),
              label: Text(
                widget.isEdit ? 'Simpan Perubahan' : 'Simpan Karyawan',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}
