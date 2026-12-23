import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'enterprise_components.dart';

/// Komponen loading standar aplikasi untuk operasi async.
class AppLoadingView extends StatelessWidget {
  final String message;

  const AppLoadingView({super.key, this.message = 'Memuat data...'});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(
                strokeWidth: 2.8,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Komponen error state standar dengan tombol Coba Lagi.
class AppErrorView extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onRetry;

  const AppErrorView({
    super.key,
    this.title = 'Gagal Memuat Data',
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: EnterpriseCard(
          borderColor: AppColors.dangerBorder,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  size: 30,
                  color: AppColors.danger,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTypography.sectionTitle,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Komponen empty state standar saat data dari server kosong.
class AppEmptyView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  const AppEmptyView({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  IconData _resolveActionIcon() {
    if (actionIcon != null) return actionIcon!;
    final lower = (actionLabel ?? '').toLowerCase();
    if (lower.contains('muat') ||
        lower.contains('ulang') ||
        lower.contains('reset') ||
        lower.contains('coba')) {
      return Icons.refresh_rounded;
    }
    return Icons.add_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: SizedBox(
          width: double.infinity,
          child: EnterpriseCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 26, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppTypography.sectionTitle,
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: onAction,
                    icon: Icon(_resolveActionIcon(), size: 18),
                    label: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Badge status reusable (Hadir, Terlambat, Izin, Sakit, Alpha, Menunggu, Disetujui, Ditolak).
class AppStatusBadge extends StatelessWidget {
  final String label;

  const AppStatusBadge({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final normalized = label.trim().toLowerCase();
    Color fg;
    Color bg;
    Color border;

    if (normalized == 'hadir' ||
        normalized == 'disetujui' ||
        normalized == 'aktif' ||
        normalized == 'hari kerja' ||
        normalized == 'disiplin') {
      fg = AppColors.success;
      bg = AppColors.successSoft;
      border = AppColors.successBorder;
    } else if (normalized == 'terlambat' ||
        normalized == 'menunggu' ||
        normalized == 'cukup disiplin') {
      fg = AppColors.warning;
      bg = AppColors.warningSoft;
      border = AppColors.warningBorder;
    } else if (normalized == 'alpha' ||
        normalized == 'ditolak' ||
        normalized == 'hari libur' ||
        normalized == 'tidak disiplin') {
      fg = AppColors.danger;
      bg = AppColors.dangerSoft;
      border = AppColors.dangerBorder;
    } else if (normalized == 'izin' || normalized == 'sakit') {
      fg = AppColors.info;
      bg = AppColors.infoSoft;
      border = AppColors.infoBorder;
    } else {
      fg = AppColors.textSecondary;
      bg = AppColors.surfaceSubtle;
      border = AppColors.border;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

/// Baris key-value konsisten untuk modal detail.
class DetailInfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool boldValue;

  const DetailInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.boldValue = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: boldValue ? FontWeight.w600 : FontWeight.w500,
                color: valueColor ?? AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
