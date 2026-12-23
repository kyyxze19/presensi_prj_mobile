import 'package:flutter/material.dart';

import '../core/config/api_config.dart';
import '../core/theme/app_theme.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/token_storage_service.dart';
import '../widgets/enterprise_components.dart';

/// Halaman Login Sistem Presensi Karyawan — Modern Enterprise Clean UI.
class LoginScreen extends StatefulWidget {
  final Function(UserModel user) onLoginSuccess;
  final AuthService? authService;
  final TokenStorageService? tokenStorage;
  final String? initialNotice;

  const LoginScreen({
    super.key,
    required this.onLoginSuccess,
    this.authService,
    this.tokenStorage,
    this.initialNotice,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  late final AuthService _authService;
  late final TokenStorageService _tokenStorage;

  bool _isPasswordVisible = false;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tokenStorage = widget.tokenStorage ?? TokenStorageService();
    _authService =
        widget.authService ?? AuthService(tokenStorage: _tokenStorage);
    _errorMessage = widget.initialNotice;
    _loadSavedBaseUrl();
  }

  /// Memuat custom Base URL dari secure storage TANPA menimpa IP custom 192.168.* milik pengguna.
  Future<void> _loadSavedBaseUrl() async {
    final savedUrl = await _tokenStorage.getCustomBaseUrl();
    if (!mounted) return;
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      setState(() {
        ApiConfig.baseUrl = ApiConfig.normalizeBaseUrl(savedUrl);
      });
    } else {
      setState(() {
        ApiConfig.baseUrl = ApiConfig.defaultBaseUrl;
      });
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final username = _usernameController.text.trim();
    final password = _passwordController.text;

    final result = await _authService.login(
      username: username,
      password: password,
    );

    if (!mounted) return;

    if (result.isSuccess && result.user != null) {
      setState(() {
        _isLoading = false;
      });
      widget.onLoginSuccess(result.user!);
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage =
            result.message ?? 'Terjadi kesalahan saat masuk ke akun.';
      });
    }
  }

  /// Dialog untuk mengubah Base URL server bagi pengujian di HP fisik.
  void _showServerConfigDialog() {
    final controller = TextEditingController(text: ApiConfig.baseUrl);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.settings_ethernet_rounded, color: AppColors.primary),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Konfigurasi Server API',
                style: AppTypography.sectionTitle,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'HP Android fisik tidak dapat mengakses "localhost" PC secara langsung. Gunakan IP Wi-Fi PC atau ADB reverse.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Base URL API Laravel',
                  hintText: 'http://192.168.1.xxx:8000/api',
                  isDense: true,
                ),
                style: const TextStyle(fontSize: 13.5),
              ),
              const SizedBox(height: 12),
              const Text('Preset Cepat:', style: AppTypography.captionBold),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _buildPresetChip(
                    'IP Wi-Fi PC',
                    'http://192.168.1.157:8000/api',
                    controller,
                  ),
                  _buildPresetChip(
                    'ADB Reverse (USB)',
                    'http://127.0.0.1:8000/api',
                    controller,
                  ),
                  _buildPresetChip(
                    'Emulator',
                    'http://10.0.2.2:8000/api',
                    controller,
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              final newUrl = ApiConfig.normalizeBaseUrl(controller.text);
              if (newUrl.isNotEmpty) {
                setState(() {
                  ApiConfig.baseUrl = newUrl;
                  _errorMessage = null;
                });
                await _tokenStorage.saveCustomBaseUrl(newUrl);
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetChip(
    String label,
    String url,
    TextEditingController controller,
  ) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: () => controller.text = url,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Clean Enterprise Logo Emblem
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppColors.primaryBorder,
                            width: 1.5,
                          ),
                          boxShadow: AppShadows.soft,
                        ),
                        child: const Icon(
                          Icons.fingerprint_rounded,
                          size: 38,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Sistem Presensi Karyawan',
                      textAlign: TextAlign.center,
                      style: AppTypography.pageTitle,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'PT Prima Rama Jaya • LBS & Naïve Bayes',
                      textAlign: TextAlign.center,
                      style: AppTypography.caption,
                    ),
                    const SizedBox(height: 28),

                    // Clean Login Card
                    EnterpriseCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Masuk Akun',
                            style: AppTypography.sectionTitle,
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Gunakan username dan password yang terdaftar.',
                            style: AppTypography.caption,
                          ),
                          const SizedBox(height: 20),

                          if (_errorMessage != null) ...[
                            EnterpriseInfoBanner.danger(
                              message: _errorMessage!,
                            ),
                            const SizedBox(height: 16),
                          ],

                          const Text(
                            'Username',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _usernameController,
                            textInputAction: TextInputAction.next,
                            enabled: !_isLoading,
                            decoration: const InputDecoration(
                              hintText: 'Contoh: admin atau nama_karyawan',
                              prefixIcon: Icon(
                                Icons.person_outline_rounded,
                                size: 20,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Username wajib diisi.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          const Text(
                            'Password',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: !_isPasswordVisible,
                            textInputAction: TextInputAction.done,
                            enabled: !_isLoading,
                            onFieldSubmitted: (_) => _handleLogin(),
                            decoration: InputDecoration(
                              hintText: 'Masukkan password Anda',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                                size: 20,
                                color: AppColors.textSecondary,
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _isPasswordVisible
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 20,
                                  color: AppColors.textSecondary,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _isPasswordVisible = !_isPasswordVisible;
                                  });
                                },
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Password wajib diisi.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 22),

                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: FilledButton(
                              onPressed: _isLoading ? null : _handleLogin,
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: AppColors.surface,
                                      ),
                                    )
                                  : const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text('Masuk ke Sistem'),
                                        SizedBox(width: 8),
                                        Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 18,
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    Center(
                      child: InkWell(
                        onTap: _showServerConfigDialog,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.settings_ethernet_rounded,
                                size: 15,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Server: ${ApiConfig.baseUrl}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.edit_outlined,
                                size: 13,
                                color: AppColors.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
