import 'package:flutter/material.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/app_theme.dart';

/// Halaman ketika token lokal masih tersimpan, tetapi server backend tidak dapat dijangkau (Offline/Timeout).
/// Token TIDAK dihapus agar pengguna tidak perlu login ulang ketika koneksi kembali pulih.
class OfflineSessionScreen extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final Future<void> Function(String newUrl) onUpdateBaseUrl;
  final VoidCallback onLogout;

  const OfflineSessionScreen({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onUpdateBaseUrl,
    required this.onLogout,
  });

  void _showServerDialog(BuildContext context) {
    final controller = TextEditingController(text: ApiConfig.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Ubah Base URL Server',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        content: SingleChildScrollView(
          child: TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'Base URL API Laravel',
              hintText: 'http://192.168.1.xxx:8000/api',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryNavy,
            ),
            onPressed: () async {
              final url = controller.text.trim();
              Navigator.of(ctx).pop();
              if (url.isNotEmpty) {
                await onUpdateBaseUrl(url);
                onRetry();
              }
            },
            child: const Text('Simpan & Coba Lagi'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppTheme.surfaceWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      color: AppTheme.warningBg,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.wifi_off_rounded,
                      size: 44,
                      color: AppTheme.warningAmber,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Server Tidak Dapat Dijangkau',
                    textAlign: TextAlign.center,
                    style: AppTypography.sectionTitle,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textDark,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Sesi login Anda tetap aman tersimpan di perangkat.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primaryNavy,
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Coba Hubungkan Ulang'),
                      onPressed: onRetry,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(
                        Icons.settings_ethernet_rounded,
                        size: 18,
                      ),
                      label: const Text('Ubah Alamat Server API'),
                      onPressed: () => _showServerDialog(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: onLogout,
                    child: const Text(
                      'Keluar & Login Akun Lain',
                      style: TextStyle(color: AppTheme.errorRed),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
