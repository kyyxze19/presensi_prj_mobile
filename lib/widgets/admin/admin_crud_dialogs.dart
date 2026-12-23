import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Badge status standar Aktif / Tidak Aktif untuk modul master data Admin.
class AdminStatusBadge extends StatelessWidget {
  final String status;

  const AdminStatusBadge({super.key, required this.status});

  bool get _isActive => status.trim().toLowerCase() == 'aktif';

  @override
  Widget build(BuildContext context) {
    final bg = _isActive ? AppTheme.successBg : AppTheme.errorBg;
    final border = _isActive ? AppTheme.successBorder : AppTheme.errorBorder;
    final fg = _isActive ? AppTheme.successGreen : AppTheme.errorDark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Text(
        status.trim().isEmpty ? '-' : status.trim(),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }
}

/// Dialog konfirmasi penghapusan standar untuk seluruh modul CRUD Admin.
///
/// Menampilkan nama data yang akan dihapus serta penjelasan bahwa data yang
/// masih memiliki relasi dengan entitas lain mungkin tidak dapat dihapus.
Future<bool> showAdminDeleteConfirmDialog({
  required BuildContext context,
  required String entityLabel,
  required String itemName,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          const Icon(Icons.delete_outline_rounded, color: AppTheme.errorRed),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Hapus $entityLabel?',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RichText(
            text: TextSpan(
              style: const TextStyle(
                fontSize: 13.5,
                color: AppTheme.textDark,
                height: 1.4,
              ),
              children: [
                TextSpan(text: 'Anda akan menghapus $entityLabel '),
                TextSpan(
                  text: '"$itemName"',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const TextSpan(text: '. Tindakan ini tidak dapat dibatalkan.'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.warningBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.warningBorder),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 17,
                  color: AppTheme.warningAmber,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Data yang masih memiliki relasi dengan karyawan atau riwayat sistem mungkin ditolak saat dihapus. Jika demikian, Anda dapat menonaktifkan statusnya sebagai gantinya.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.warningAmber,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  return result == true;
}

/// Dialog yang ditampilkan ketika penghapusan ditolak backend dengan HTTP 422
/// karena data masih digunakan entitas lain, menawarkan opsi cepat Nonaktifkan.
Future<bool> showAdminDeleteBlockedDialog({
  required BuildContext context,
  required String entityLabel,
  required String itemName,
  required String backendMessage,
  bool showDeactivateOption = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppTheme.warningAmber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$entityLabel Tidak Dapat Dihapus',
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            backendMessage,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.textDark,
              height: 1.4,
            ),
          ),
          if (showDeactivateOption) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.infoBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.infoBorder),
              ),
              child: Text(
                'Saran: Ubah status $entityLabel "$itemName" menjadi Tidak Aktif agar data historis tetap terjaga.',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.infoDark,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Tutup'),
        ),
        if (showDeactivateOption)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryNavy,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.block_rounded, size: 17),
            label: Text('Nonaktifkan $entityLabel'),
          ),
      ],
    ),
  );
  return result == true;
}

/// Helper notifikasi SnackBar sukses standar Admin.
void showAdminSuccessSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.successGreen,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

/// Helper notifikasi SnackBar gagal standar Admin.
void showAdminErrorSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorRed,
        behavior: SnackBarBehavior.floating,
      ),
    );
}
