import 'package:flutter/material.dart';

import '../core/config/api_config.dart';
import '../core/theme/app_theme.dart';
import '../models/user_model.dart';
import 'enterprise_components.dart';
import 'state_feedback_views.dart';

/// Panel Profil reusable bergaya Modern Enterprise Clean UI
/// untuk tab Profil pada AdminShell, HrShell, dan KaryawanShell.
///
/// Menampilkan hanya data aktual yang tersedia dari `UserModel` (`GET /api/user` & `GET /api/profile`)
/// tanpa membuat data dummy.
class ProfilePanelView extends StatelessWidget {
  final UserModel user;
  final VoidCallback onLogout;
  final VoidCallback? onRefreshProfile;
  final VoidCallback? onChangePassword;

  const ProfilePanelView({
    super.key,
    required this.user,
    required this.onLogout,
    this.onRefreshProfile,
    this.onChangePassword,
  });

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: AppColors.danger),
            SizedBox(width: 8),
            Text(
              'Keluar Akun',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari aplikasi? '
          'Token sesi akan dicabut di server dan dihapus dari perangkat.',
          style: TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () {
              Navigator.of(ctx).pop();
              onLogout();
            },
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initial = user.displayName.isNotEmpty
        ? user.displayName[0].toUpperCase()
        : (user.username.isNotEmpty ? user.username[0].toUpperCase() : 'U');
    final showUnitKerjaSeparately =
        user.unitKerja != null &&
        user.unitKerja!.toLowerCase() !=
            (user.departmentName ?? '').toLowerCase();

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        // Enterprise Profile Header (clean surface, zero heavy gradient)
        EnterpriseCard(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primaryBorder,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '@${user.username} • ${user.roleDisplayLabel}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (user.positionName != null ||
                        user.departmentName != null) ...[
                      const SizedBox(height: 8),
                      EnterprisePillBadge(
                        label: [
                          if (user.positionName != null) user.positionName!,
                          if (user.departmentName != null) user.departmentName!,
                        ].join(' • '),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (user.hasEmployeeProfileData) ...[
          const SizedBox(height: 14),
          EnterpriseCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      user.idEmployee != null || user.isKaryawan
                          ? Icons.badge_outlined
                          : Icons.person_outline_rounded,
                      size: 19,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      user.idEmployee != null || user.isKaryawan
                          ? 'Profil Karyawan'
                          : 'Identitas Pengguna',
                      style: AppTypography.cardTitle,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 6),
                if (user.namaLengkap != null)
                  _buildRow(
                    user.idEmployee != null || user.isKaryawan
                        ? 'Nama Karyawan'
                        : 'Nama Lengkap',
                    user.namaLengkap!,
                  ),
                if (user.nik != null) _buildRow('NIK', user.nik!),
                if (user.employeeCode != null)
                  _buildRow('Kode Karyawan', user.employeeCode!),
                if (user.email != null) _buildRow('Email', user.email!),
                if (user.noTelepon != null)
                  _buildRow('Nomor Telepon', user.noTelepon!),
                if (user.departmentName != null)
                  _buildRow('Departemen', user.departmentName!),
                if (user.positionName != null)
                  _buildRow('Jabatan', user.positionName!),
                if (showUnitKerjaSeparately)
                  _buildRow('Unit Kerja', user.unitKerja!),
                if (user.statusKaryawan != null)
                  _buildBadgeRow('Status Karyawan', user.statusKaryawan!),
                if (user.scheduleName != null)
                  _buildRow(
                    'Jadwal Aktif',
                    user.formattedOperationalHours != null
                        ? '${user.scheduleName!} (${user.formattedOperationalHours})'
                        : user.scheduleName!,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        EnterpriseCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.manage_accounts_outlined,
                    size: 19,
                    color: AppColors.primary,
                  ),
                  SizedBox(width: 8),
                  Text('Informasi Akun', style: AppTypography.cardTitle),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 6),
              _buildRow('Username', user.username),
              _buildRow('ID Pengguna', '#${user.idUser}'),
              _buildRow(
                'ID Karyawan',
                user.idEmployee != null
                    ? '#${user.idEmployee}'
                    : 'Tidak tertaut',
              ),
              _buildRow('Role', user.role.toUpperCase()),
              _buildBadgeRow('Status Akun', user.statusUser ?? 'Aktif'),
              const Divider(height: 20),
              _buildRow('Server API', ApiConfig.baseUrl),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (onChangePassword != null) ...[
          FilledButton.icon(
            icon: const Icon(Icons.lock_reset_rounded, size: 19),
            label: const Text('Ubah Password'),
            onPressed: onChangePassword,
          ),
          const SizedBox(height: 10),
        ],
        if (onRefreshProfile != null) ...[
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Segarkan Profil'),
            onPressed: onRefreshProfile,
          ),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.dangerSoft,
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: AppColors.dangerBorder),
          ),
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: const Text('Keluar dari Akun (Logout)'),
          onPressed: () => _confirmLogout(context),
        ),
      ],
    );
  }

  Widget _buildRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadgeRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          AppStatusBadge(label: value),
        ],
      ),
    );
  }
}
