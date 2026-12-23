import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/department_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_organization_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';

/// Form Tambah / Edit Departemen khusus Admin (`POST/PUT /api/departments`).
class DepartmentFormScreen extends StatefulWidget {
  final UserModel user;
  final DepartmentModel? existing;
  final AdminOrganizationService? service;

  const DepartmentFormScreen({
    super.key,
    required this.user,
    this.existing,
    this.service,
  });

  bool get isEdit => existing != null;

  @override
  State<DepartmentFormScreen> createState() => _DepartmentFormScreenState();
}

class _DepartmentFormScreenState extends State<DepartmentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AdminOrganizationService _service;
  late final TextEditingController _kodeController;
  late final TextEditingController _namaController;
  late final TextEditingController _deskripsiController;
  late String _status;

  bool _isSubmitting = false;
  String? _submitError;
  Map<String, List<String>> _serverFieldErrors = const {};

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AdminOrganizationService();
    _kodeController = TextEditingController(
      text: widget.existing?.kodeDepartemen ?? '',
    );
    _namaController = TextEditingController(
      text: widget.existing?.namaDepartemen ?? '',
    );
    _deskripsiController = TextEditingController(
      text: widget.existing?.deskripsi ?? '',
    );
    _status =
        DepartmentValidator.validStatuses.contains(
          widget.existing?.statusDepartemen,
        )
        ? widget.existing!.statusDepartemen
        : 'Aktif';
  }

  @override
  void dispose() {
    _kodeController.dispose();
    _namaController.dispose();
    _deskripsiController.dispose();
    super.dispose();
  }

  String? _fieldError(String key) {
    final list = _serverFieldErrors[key];
    return (list != null && list.isNotEmpty) ? list.first : null;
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
        ? await _service.updateDepartment(
            widget.existing!.idDepartment,
            kodeDepartemen: _kodeController.text,
            namaDepartemen: _namaController.text,
            deskripsi: _deskripsiController.text,
            includeDeskripsi: true,
            statusDepartemen: _status,
          )
        : await _service.createDepartment(
            kodeDepartemen: _kodeController.text,
            namaDepartemen: _namaController.text,
            deskripsi: _deskripsiController.text,
            statusDepartemen: _status,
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
      title: widget.isEdit ? 'Edit Departemen' : 'Tambah Departemen',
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
              const SizedBox(height: 14),
            ],
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surfaceWhite,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _kodeController,
                    maxLength: DepartmentValidator.maxCodeLength,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'Kode Departemen *',
                      hintText: 'Contoh: DEPT-OPS',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('kode_departemen'),
                    ),
                    validator: DepartmentValidator.validateKode,
                    enabled: !_isSubmitting,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _namaController,
                    maxLength: DepartmentValidator.maxNameLength,
                    decoration: InputDecoration(
                      labelText: 'Nama Departemen *',
                      hintText: 'Contoh: Operasional & Produksi',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('nama_departemen'),
                    ),
                    validator: DepartmentValidator.validateNama,
                    enabled: !_isSubmitting,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _deskripsiController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Deskripsi (Opsional)',
                      hintText: 'Keterangan singkat unit kerja/departemen',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('deskripsi'),
                    ),
                    enabled: !_isSubmitting,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: InputDecoration(
                      labelText: 'Status Departemen',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('status_departemen'),
                    ),
                    items: DepartmentValidator.validStatuses
                        .map(
                          (s) => DropdownMenuItem<String>(
                            value: s,
                            child: Text(s),
                          ),
                        )
                        .toList(),
                    onChanged: _isSubmitting
                        ? null
                        : (v) {
                            if (v != null) setState(() => _status = v);
                          },
                    validator: DepartmentValidator.validateStatus,
                  ),
                ],
              ),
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
                widget.isEdit ? 'Simpan Perubahan' : 'Simpan Departemen',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
