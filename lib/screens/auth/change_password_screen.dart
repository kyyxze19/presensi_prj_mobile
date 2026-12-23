import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../state/auth_controller.dart';
import '../../widgets/enterprise_components.dart';

/// Halaman Ubah Password akun (`PUT /api/profile/password`).
///
/// Kontrak backend Laravel (`AuthController@updatePassword`):
/// - Field: `current_password`, `new_password`, `new_password_confirmation`
/// - Validasi: semua wajib diisi, `new_password` minimal 6 karakter & cocok konfirmasi
/// - Setelah sukses: sesi login saat ini TETAP AKTIF (backend hanya mencabut token perangkat lain).
/// - Keamanan: Password tidak pernah dicetak ke log.
class ChangePasswordScreen extends StatefulWidget {
  final AuthService? authService;

  const ChangePasswordScreen({super.key, this.authService});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;

  String? _errorMessage;
  Map<String, List<String>> _fieldErrors = const {};
  String? _successMessage;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  AuthService _resolveAuthService() {
    if (widget.authService != null) return widget.authService!;
    try {
      return Provider.of<AuthController>(context, listen: false).authService;
    } catch (_) {
      return AuthService();
    }
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;

    setState(() {
      _errorMessage = null;
      _fieldErrors = const {};
      _successMessage = null;
    });

    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;

    setState(() => _isSubmitting = true);

    final authService = _resolveAuthService();
    final result = await authService.updatePassword(
      currentPassword: _currentPasswordController.text,
      newPassword: _newPasswordController.text,
      newPasswordConfirmation: _confirmPasswordController.text,
    );

    if (!mounted) return;

    if (result.isSuccess) {
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();

      setState(() {
        _isSubmitting = false;
        _obscureCurrent = true;
        _obscureNew = true;
        _obscureConfirm = true;
        _errorMessage = null;
        _fieldErrors = const {};
        _successMessage =
            '${result.message} Sesi login Anda pada perangkat ini tetap aktif.';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: AppTheme.successGreen,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    setState(() {
      _isSubmitting = false;
      _errorMessage = result.message;
      _fieldErrors = result.fieldErrors;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Ubah Password',
        subtitle: 'Keamanan akun Anda',
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.infoBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.infoBorder),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 18,
                    color: AppTheme.infoBlue,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Gunakan password baru minimal 6 karakter dan berbeda dari password lama. Setelah password diperbarui, sesi di perangkat ini tetap aktif.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textDark,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_successMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.successBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.successBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 20,
                      color: AppTheme.successGreen,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _successMessage!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.successGreen,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              _buildErrorBanner(_errorMessage!, _fieldErrors),
            ],
            const SizedBox(height: 14),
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
                    'Formulir Ubah Password',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const Key('field_current_password'),
                    controller: _currentPasswordController,
                    enabled: !_isSubmitting,
                    obscureText: _obscureCurrent,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Password Lama',
                      prefixIcon: const Icon(Icons.lock_clock_outlined),
                      suffixIcon: IconButton(
                        tooltip: _obscureCurrent
                            ? 'Tampilkan password lama'
                            : 'Sembunyikan password lama',
                        icon: Icon(
                          _obscureCurrent
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _obscureCurrent = !_obscureCurrent),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: PasswordChangeValidator.validateCurrentPassword,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const Key('field_new_password'),
                    controller: _newPasswordController,
                    enabled: !_isSubmitting,
                    obscureText: _obscureNew,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: 'Password Baru',
                      helperText: 'Minimal 6 karakter',
                      prefixIcon: const Icon(Icons.vpn_key_outlined),
                      suffixIcon: IconButton(
                        tooltip: _obscureNew
                            ? 'Tampilkan password baru'
                            : 'Sembunyikan password baru',
                        icon: Icon(
                          _obscureNew
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _obscureNew = !_obscureNew),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) =>
                        PasswordChangeValidator.validateNewPassword(
                          value,
                          currentPassword: _currentPasswordController.text,
                        ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const Key('field_confirm_password'),
                    controller: _confirmPasswordController,
                    enabled: !_isSubmitting,
                    obscureText: _obscureConfirm,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: 'Konfirmasi Password Baru',
                      prefixIcon: const Icon(Icons.verified_user_outlined),
                      suffixIcon: IconButton(
                        tooltip: _obscureConfirm
                            ? 'Tampilkan konfirmasi password'
                            : 'Sembunyikan konfirmasi password',
                        icon: Icon(
                          _obscureConfirm
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _obscureConfirm = !_obscureConfirm),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) =>
                        PasswordChangeValidator.validateConfirmPassword(
                          value,
                          newPassword: _newPasswordController.text,
                        ),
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
                          : const Icon(Icons.save_outlined, size: 18),
                      label: Text(
                        _isSubmitting
                            ? 'Menyimpan Password...'
                            : 'Simpan Password Baru',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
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
            size: 20,
            color: AppTheme.errorRed,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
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
