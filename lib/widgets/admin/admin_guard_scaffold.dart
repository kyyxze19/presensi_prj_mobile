import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/user_model.dart';
import '../enterprise_components.dart';

/// Pembungkus Scaffold dengan penjagaan RBAC khusus Administrator (`user.isAdmin`).
///
/// Menjamin role selain `admin` (HR, Karyawan, maupun role tak dikenal) tidak
/// pernah melihat konten, tombol aksi, maupun tombol tambah CRUD Admin.
class AdminGuardScaffold extends StatelessWidget {
  final UserModel user;
  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final String? primaryActionLabel;
  final IconData? primaryActionIcon;
  final VoidCallback? onPrimaryAction;
  final Widget body;
  final Widget? bottomNavigationBar;

  const AdminGuardScaffold({
    super.key,
    required this.user,
    required this.title,
    this.subtitle,
    this.actions,
    this.floatingActionButton,
    this.primaryActionLabel,
    this.primaryActionIcon,
    this.onPrimaryAction,
    required this.body,
    this.bottomNavigationBar,
  });

  Widget? _buildBottomArea() {
    final hasPrimaryAction = primaryActionLabel != null;
    if (!hasPrimaryAction && bottomNavigationBar == null) {
      return null;
    }

    if (!hasPrimaryAction) {
      return bottomNavigationBar;
    }

    final actionBar = Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SizedBox(
        height: 40,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          ),
          onPressed: onPrimaryAction,
          icon: Icon(primaryActionIcon ?? Icons.add_rounded, size: 18),
          label: Text(primaryActionLabel!),
        ),
      ),
    );

    if (bottomNavigationBar == null) {
      return SafeArea(top: false, child: actionBar);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [actionBar, bottomNavigationBar!],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!user.isAdmin) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: buildEnterpriseAppBar(title: title),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: EnterpriseCard(
              borderColor: AppColors.dangerBorder,
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      color: AppColors.dangerSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.admin_panel_settings_outlined,
                      size: 36,
                      color: AppColors.danger,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Akses Khusus Administrator',
                    textAlign: TextAlign.center,
                    style: AppTypography.sectionTitle,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Halaman pengelolaan master data ini hanya dapat diakses oleh akun dengan role Administrator.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: buildEnterpriseAppBar(
        title: title,
        subtitle: subtitle,
        actions: actions,
      ),
      body: body,
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: _buildBottomArea(),
    );
  }
}
