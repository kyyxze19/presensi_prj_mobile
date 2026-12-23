import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/user_model.dart';
import '../../widgets/enterprise_components.dart';

/// Halaman Akses Ditolak apabila role akun tidak termasuk (`admin`, `hr`, `karyawan`).
/// Memastikan sistem TIDAK pernah melakukan fallback `else = karyawan`.
class AccessDeniedScreen extends StatelessWidget {
  final UserModel user;
  final VoidCallback onLogout;

  const AccessDeniedScreen({
    super.key,
    required this.user,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(title: 'Akses Ditolak'),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surfaceWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.errorBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: const BoxDecoration(
                    color: AppTheme.errorBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.gpp_bad_rounded,
                    size: 46,
                    color: AppTheme.errorRed,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Role Tidak Dikenal',
                  style: AppTypography.sectionTitle,
                ),
                const SizedBox(height: 8),
                Text(
                  'Akun "${user.username}" memiliki role "${user.role.isEmpty ? "(kosong)" : user.role}" '
                  'yang tidak terdaftar dalam sistem (role sah: admin, hr, karyawan).\n\n'
                  'Demi keamanan RBAC, dashboard tidak dibuka. Silakan hubungi Administrator.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textDark,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.errorRed,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Keluar Akun (Logout)'),
                    onPressed: onLogout,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
