import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';

/// Komponen pagination reusable untuk seluruh daftar modul Admin.
class AdminPaginationBar extends StatelessWidget {
  final PaginatedMeta meta;
  final bool isLoading;
  final ValueChanged<int> onPageChanged;

  const AdminPaginationBar({
    super.key,
    required this.meta,
    required this.onPageChanged,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final canPrev = !isLoading && meta.hasPreviousPage;
    final canNext = !isLoading && meta.hasNextPage;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: canPrev
                ? () => onPageChanged(meta.currentPage - 1)
                : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
            label: const Text('Sebelumnya', style: TextStyle(fontSize: 12.5)),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Hal. ${meta.currentPage} / ${meta.lastPage}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  'Total ${meta.total} data',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: canNext
                ? () => onPageChanged(meta.currentPage + 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
            iconAlignment: IconAlignment.end,
            label: const Text('Berikutnya', style: TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}
