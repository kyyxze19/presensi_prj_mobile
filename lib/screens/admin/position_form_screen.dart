import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/position_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_organization_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';

/// Form Tambah / Edit Jabatan khusus Admin (`POST/PUT /api/positions`).
class PositionFormScreen extends StatefulWidget {
  final UserModel user;
  final PositionModel? existing;
  final AdminOrganizationService? service;

  const PositionFormScreen({
    super.key,
    required this.user,
    this.existing,
    this.service,
  });

  bool get isEdit => existing != null;

  @override
  State<PositionFormScreen> createState() => _PositionFormScreenState();
}

class _PositionFormScreenState extends State<PositionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AdminOrganizationService _service;
  late final TextEditingController _kodeController;
  late final TextEditingController _namaController;
  late final TextEditingController _levelController;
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
      text: widget.existing?.kodeJabatan ?? '',
    );
    _namaController = TextEditingController(
      text: widget.existing?.namaJabatan ?? '',
    );
    _levelController = TextEditingController(
      text: widget.existing?.levelJabatan ?? '',
    );
    _deskripsiController = TextEditingController(
      text: widget.existing?.deskripsi ?? '',
    );
    _status =
        PositionValidator.validStatuses.contains(widget.existing?.statusJabatan)
        ? widget.existing!.statusJabatan
        : 'Aktif';
  }

  @override
  void dispose() {
    _kodeController.dispose();
    _namaController.dispose();
    _levelController.dispose();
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
        ? await _service.updatePosition(
            widget.existing!.idPosition,
            kodeJabatan: _kodeController.text,
            namaJabatan: _namaController.text,
            levelJabatan: _levelController.text,
            includeLevelJabatan: true,
            deskripsi: _deskripsiController.text,
            includeDeskripsi: true,
            statusJabatan: _status,
          )
        : await _service.createPosition(
            kodeJabatan: _kodeController.text,
            namaJabatan: _namaController.text,
            levelJabatan: _levelController.text,
            deskripsi: _deskripsiController.text,
            statusJabatan: _status,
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
      title: widget.isEdit ? 'Edit Jabatan' : 'Tambah Jabatan',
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
                    maxLength: PositionValidator.maxCodeLength,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'Kode Jabatan *',
                      hintText: 'Contoh: JAB-SPV',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('kode_jabatan'),
                    ),
                    validator: PositionValidator.validateKode,
                    enabled: !_isSubmitting,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _namaController,
                    maxLength: PositionValidator.maxNameLength,
                    decoration: InputDecoration(
                      labelText: 'Nama Jabatan *',
                      hintText: 'Contoh: Supervisor Produksi',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('nama_jabatan'),
                    ),
                    validator: PositionValidator.validateNama,
                    enabled: !_isSubmitting,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _levelController,
                    maxLength: PositionValidator.maxLevelLength,
                    decoration: InputDecoration(
                      labelText: 'Level Jabatan (Opsional)',
                      hintText: 'Contoh: Staff / Supervisor / Manager',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('level_jabatan'),
                    ),
                    validator: PositionValidator.validateLevel,
                    enabled: !_isSubmitting,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _deskripsiController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Deskripsi (Opsional)',
                      hintText: 'Ringkasan tanggung jawab jabatan',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('deskripsi'),
                    ),
                    enabled: !_isSubmitting,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: InputDecoration(
                      labelText: 'Status Jabatan',
                      border: const OutlineInputBorder(),
                      errorText: _fieldError('status_jabatan'),
                    ),
                    items: PositionValidator.validStatuses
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
                    validator: PositionValidator.validateStatus,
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
                widget.isEdit ? 'Simpan Perubahan' : 'Simpan Jabatan',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
