import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/admin_user_model.dart';
import '../../models/employee_model.dart';
import '../../models/user_model.dart';
import '../../services/admin/admin_employee_service.dart';
import '../../services/admin/admin_user_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';

/// Form Tambah / Edit Akun Pengguna & Reset Password khusus Admin.
///
/// Endpoint:
/// - `POST /api/users` (Create: `password` wajib min 6)
/// - `PUT /api/users/{id}` (Edit: `password` opsional; tidak dikirim jika kosong)
///
/// Aturan keamanan & bisnis:
/// - Password tidak pernah ditampilkan ulang atau di-prefill.
/// - Field konfirmasi password hanya divalidasi di UI (tidak dikirim ke backend).
/// - Jika `role == 'karyawan'`, `id_employee` wajib dipilih.
/// - Karyawan yang sudah terhubung ke akun lain disaring agar tidak duplikat.
/// - Admin tidak dapat menurunkan role atau menonaktifkan akun sendiri.
class UserFormScreen extends StatefulWidget {
  final UserModel user;
  final AdminUserModel? existing;
  final AdminUserService? userService;
  final AdminEmployeeService? employeeService;

  const UserFormScreen({
    super.key,
    required this.user,
    this.existing,
    this.userService,
    this.employeeService,
  });

  bool get isEdit => existing != null;

  @override
  State<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends State<UserFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AdminUserService _userService;
  late final AdminEmployeeService _employeeService;

  late final TextEditingController _usernameController;
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  late String _role;
  late String _statusUser;
  int? _selectedEmployeeId;

  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  bool _isLoadingEmployees = true;
  String? _employeeLoadWarning;
  List<EmployeeModel> _employees = const [];
  Set<int> _linkedEmployeeIdsByOthers = const {};

  bool _isSubmitting = false;
  String? _submitError;
  Map<String, List<String>> _serverFieldErrors = const {};

  bool get _isEditingSelf =>
      widget.isEdit && widget.existing!.idUser == widget.user.idUser;

  @override
  void initState() {
    super.initState();
    _userService = widget.userService ?? AdminUserService();
    _employeeService = widget.employeeService ?? AdminEmployeeService();

    final e = widget.existing;
    _usernameController = TextEditingController(text: e?.username ?? '');
    _role = AdminUserValidator.validRoles.contains(e?.role.toLowerCase())
        ? e!.role.toLowerCase()
        : 'karyawan';
    _statusUser = AdminUserValidator.validStatuses.contains(e?.statusUser)
        ? e!.statusUser
        : 'Aktif';
    _selectedEmployeeId = e?.idEmployee;

    if (widget.user.isAdmin) {
      _loadEmployeeOptions();
    } else {
      _isLoadingEmployees = false;
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployeeOptions() async {
    setState(() {
      _isLoadingEmployees = true;
      _employeeLoadWarning = null;
    });

    final empRes = await _employeeService.fetchEmployees(perPage: 100);
    final usersRes = await _userService.fetchUsers(perPage: 100);

    if (!mounted) return;

    final usedByOthers = <int>{};
    if (usersRes.isSuccess) {
      for (final u in usersRes.items) {
        if (u.idEmployee != null && u.idUser != widget.existing?.idUser) {
          usedByOthers.add(u.idEmployee!);
        }
      }
    }

    setState(() {
      _employees = empRes.isSuccess ? empRes.items : const [];
      _linkedEmployeeIdsByOthers = usedByOthers;
      if (!empRes.isSuccess) {
        _employeeLoadWarning =
            'Daftar karyawan gagal dimuat (${empRes.message}).';
      }
      _isLoadingEmployees = false;
    });
  }

  String? _fieldError(String key) {
    final list = _serverFieldErrors[key];
    return (list != null && list.isNotEmpty) ? list.first : null;
  }

  List<EmployeeModel> get _availableEmployees {
    return _employees.where((emp) {
      if (emp.idEmployee == _selectedEmployeeId) return true;
      return !_linkedEmployeeIdsByOthers.contains(emp.idEmployee);
    }).toList();
  }

  List<DropdownMenuItem<int?>> _buildEmployeeItems() {
    final items = <DropdownMenuItem<int?>>[
      DropdownMenuItem<int?>(
        value: null,
        child: Text(
          _role == 'karyawan'
              ? '— Pilih Karyawan (Wajib) —'
              : '— Tidak ditautkan (Opsional) —',
        ),
      ),
    ];

    final available = _availableEmployees;
    final addedIds = <int>{};
    for (final emp in available) {
      addedIds.add(emp.idEmployee);
      items.add(
        DropdownMenuItem<int?>(
          value: emp.idEmployee,
          child: Text(emp.displayLabel, overflow: TextOverflow.ellipsis),
        ),
      );
    }

    // Pertahankan relasi karyawan eksisting pada mode edit jika belum ada di list
    if (_selectedEmployeeId != null &&
        !addedIds.contains(_selectedEmployeeId)) {
      final fallbackLabel =
          widget.existing?.employeeDisplayLabel ??
          'Karyawan #$_selectedEmployeeId';
      items.add(
        DropdownMenuItem<int?>(
          value: _selectedEmployeeId,
          child: Text(fallbackLabel, overflow: TextOverflow.ellipsis),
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

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() => _isSubmitting = true);

    final rawPassword = _passwordController.text;
    final res = widget.isEdit
        ? await _userService.updateUser(
            widget.existing!.idUser,
            username: _usernameController.text,
            password: rawPassword.isEmpty ? null : rawPassword,
            role: _role,
            idEmployee: _selectedEmployeeId,
            includeIdEmployee: true,
            statusUser: _statusUser,
          )
        : await _userService.createUser(
            username: _usernameController.text,
            password: rawPassword,
            role: _role,
            idEmployee: _selectedEmployeeId,
            statusUser: _statusUser,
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
    final availableCount = _availableEmployees.length;

    return AdminGuardScaffold(
      user: widget.user,
      title: widget.isEdit ? 'Edit Akun Pengguna' : 'Tambah Akun Pengguna',
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_isEditingSelf) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 18,
                      color: AppTheme.warningAmber,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Proteksi Akun Sendiri: Anda tidak dapat menurunkan role admin atau menonaktifkan akun yang sedang digunakan login.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.warningAmber,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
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
            if (_employeeLoadWarning != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: Text(
                  _employeeLoadWarning!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.warningAmber,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _buildSectionCard(
              title: 'Informasi Akun & Hak Akses',
              children: [
                TextFormField(
                  controller: _usernameController,
                  maxLength: AdminUserValidator.maxUsernameLength,
                  decoration: InputDecoration(
                    labelText: 'Username *',
                    hintText: 'Contoh: budi_karyawan',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('username'),
                  ),
                  validator: AdminUserValidator.validateUsername,
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: InputDecoration(
                    labelText: 'Role Pengguna *',
                    helperText: _isEditingSelf
                        ? 'Role admin akun sendiri dikunci untuk keamanan.'
                        : null,
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('role'),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'hr', child: Text('HR')),
                    DropdownMenuItem(
                      value: 'karyawan',
                      child: Text('Karyawan'),
                    ),
                  ],
                  onChanged: (_isSubmitting || _isEditingSelf)
                      ? null
                      : (v) {
                          if (v != null) {
                            setState(() => _role = v);
                          }
                        },
                  validator: AdminUserValidator.validateRole,
                ),
                const SizedBox(height: 12),
                if (_isLoadingEmployees)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: LinearProgressIndicator(color: AppTheme.primaryNavy),
                  ),
                DropdownButtonFormField<int?>(
                  initialValue: _selectedEmployeeId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _role == 'karyawan'
                        ? 'Tautkan Data Karyawan *'
                        : 'Tautkan Data Karyawan (Opsional)',
                    helperText: !_isLoadingEmployees && availableCount == 0
                        ? 'Semua karyawan yang dimuat sudah memiliki akun atau belum ada data karyawan.'
                        : (_linkedEmployeeIdsByOthers.isNotEmpty
                              ? 'Karyawan yang sudah terhubung ke akun lain disembunyikan.'
                              : null),
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('id_employee'),
                  ),
                  items: _buildEmployeeItems(),
                  onChanged: _isSubmitting
                      ? null
                      : (v) => setState(() => _selectedEmployeeId = v),
                  validator: (v) => AdminUserValidator.validateEmployeeForRole(
                    role: _role,
                    idEmployee: v,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _statusUser,
                  decoration: InputDecoration(
                    labelText: 'Status Akun',
                    helperText: _isEditingSelf
                        ? 'Akun sendiri tidak dapat dinonaktifkan.'
                        : null,
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('status_user'),
                  ),
                  items: AdminUserValidator.validStatuses
                      .map(
                        (s) =>
                            DropdownMenuItem<String>(value: s, child: Text(s)),
                      )
                      .toList(),
                  onChanged: (_isSubmitting || _isEditingSelf)
                      ? null
                      : (v) {
                          if (v != null) setState(() => _statusUser = v);
                        },
                  validator: AdminUserValidator.validateStatus,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildSectionCard(
              title: widget.isEdit
                  ? 'Reset Password (Opsional)'
                  : 'Keamanan Password',
              children: [
                if (widget.isEdit)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Kosongkan kedua kolom di bawah apabila tidak ingin mengubah password akun ini.',
                      style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                    ),
                  ),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: widget.isEdit
                        ? 'Password Baru (Opsional)'
                        : 'Password *',
                    hintText: 'Minimal 6 karakter',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('password'),
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword
                          ? 'Tampilkan password'
                          : 'Sembunyikan password',
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (v) => AdminUserValidator.validatePassword(
                    v,
                    isRequired: !widget.isEdit,
                  ),
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirm,
                  decoration: InputDecoration(
                    labelText: widget.isEdit
                        ? 'Konfirmasi Password Baru'
                        : 'Konfirmasi Password *',
                    hintText: 'Ulangi password yang sama',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _obscureConfirm
                          ? 'Tampilkan konfirmasi'
                          : 'Sembunyikan konfirmasi',
                      icon: Icon(
                        _obscureConfirm
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () =>
                          setState(() => _obscureConfirm = !_obscureConfirm),
                    ),
                  ),
                  validator: (v) =>
                      AdminUserValidator.validatePasswordConfirmation(
                        password: _passwordController.text,
                        confirmation: v,
                        isRequired: !widget.isEdit,
                      ),
                  enabled: !_isSubmitting,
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
                widget.isEdit ? 'Simpan Perubahan' : 'Simpan Akun Pengguna',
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
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}
