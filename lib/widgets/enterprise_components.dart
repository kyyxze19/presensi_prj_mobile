import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Kartu permukaan standar Modern Enterprise Clean UI.
class EnterpriseCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final double borderRadius;
  final bool subtleShadow;
  final VoidCallback? onTap;

  const EnterpriseCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.color,
    this.borderColor,
    this.borderRadius = AppRadius.lg,
    this.subtleShadow = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final decoration = BoxDecoration(
      color: color ?? AppColors.surface,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: borderColor ?? AppColors.border),
      boxShadow: subtleShadow ? AppShadows.card : null,
    );

    if (onTap == null) {
      return Container(padding: padding, decoration: decoration, child: child);
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(borderRadius),
        child: Ink(padding: padding, decoration: decoration, child: child),
      ),
    );
  }
}

/// Header bagian halaman dengan judul semibold & aksi opsional.
class EnterpriseSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const EnterpriseSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTypography.sectionTitle),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: AppTypography.caption),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Kartu statistik ringkas yang informatif untuk Dashboard Admin, HR, & Karyawan.
class EnterpriseStatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? helper;
  final Color accentColor;
  final Color? softBackground;

  const EnterpriseStatCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.helper,
    this.accentColor = AppColors.primary,
    this.softBackground,
  });

  @override
  Widget build(BuildContext context) {
    return EnterpriseCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: softBackground ?? accentColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: accentColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          if (helper != null && helper!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              helper!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Banner status lembut (soft tinted) untuk info, sukses, peringatan, atau error.
class EnterpriseInfoBanner extends StatelessWidget {
  final IconData icon;
  final String message;
  final Color foregroundColor;
  final Color backgroundColor;
  final Color borderColor;
  final Widget? trailing;

  const EnterpriseInfoBanner({
    super.key,
    required this.icon,
    required this.message,
    required this.foregroundColor,
    required this.backgroundColor,
    required this.borderColor,
    this.trailing,
  });

  factory EnterpriseInfoBanner.info({
    Key? key,
    required String message,
    IconData icon = Icons.info_outline_rounded,
    Widget? trailing,
  }) => EnterpriseInfoBanner(
    key: key,
    icon: icon,
    message: message,
    foregroundColor: AppColors.infoDark,
    backgroundColor: AppColors.infoSoft,
    borderColor: AppColors.infoBorder,
    trailing: trailing,
  );

  factory EnterpriseInfoBanner.warning({
    Key? key,
    required String message,
    IconData icon = Icons.warning_amber_rounded,
    Widget? trailing,
  }) => EnterpriseInfoBanner(
    key: key,
    icon: icon,
    message: message,
    foregroundColor: AppColors.warningDark,
    backgroundColor: AppColors.warningSoft,
    borderColor: AppColors.warningBorder,
    trailing: trailing,
  );

  factory EnterpriseInfoBanner.danger({
    Key? key,
    required String message,
    IconData icon = Icons.error_outline_rounded,
    Widget? trailing,
  }) => EnterpriseInfoBanner(
    key: key,
    icon: icon,
    message: message,
    foregroundColor: AppColors.dangerDark,
    backgroundColor: AppColors.dangerSoft,
    borderColor: AppColors.dangerBorder,
    trailing: trailing,
  );

  factory EnterpriseInfoBanner.success({
    Key? key,
    required String message,
    IconData icon = Icons.check_circle_outline_rounded,
    Widget? trailing,
  }) => EnterpriseInfoBanner(
    key: key,
    icon: icon,
    message: message,
    foregroundColor: AppColors.successDark,
    backgroundColor: AppColors.successSoft,
    borderColor: AppColors.successBorder,
    trailing: trailing,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 19, color: foregroundColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                color: foregroundColor,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// Pill badge lembut untuk role, kategori, atau metadata ringkas.
class EnterprisePillBadge extends StatelessWidget {
  final String label;
  final Color foregroundColor;
  final Color backgroundColor;
  final Color borderColor;
  final IconData? icon;
  final double? borderRadius;

  const EnterprisePillBadge({
    super.key,
    required this.label,
    this.foregroundColor = AppColors.primary,
    this.backgroundColor = AppColors.primarySoft,
    this.borderColor = AppColors.primaryBorder,
    this.icon,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius ?? AppRadius.pill),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foregroundColor),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              softWrap: true,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: foregroundColor,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pembungkus AppBar Modern Enterprise Clean dengan subtitle rapi.
PreferredSizeWidget buildEnterpriseAppBar({
  required String title,
  String? subtitle,
  List<Widget>? actions,
  bool automaticallyImplyLeading = true,
}) {
  return AppBar(
    automaticallyImplyLeading: automaticallyImplyLeading,
    backgroundColor: AppColors.surface,
    foregroundColor: AppColors.textPrimary,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    title: subtitle == null
        ? Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
              letterSpacing: -0.2,
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
    actions: actions,
  );
}
