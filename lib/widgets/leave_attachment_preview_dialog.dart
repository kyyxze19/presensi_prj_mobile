import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/leave_request_model.dart';
import '../services/leave_request_service.dart';
import '../services/pdf_preview_renderer.dart';
import 'enterprise_components.dart';

/// Halaman pratinjau lampiran izin/sakit secara terautentikasi (JPG/JPEG, PNG, PDF).
///
/// - Mengambil bytes dari `GET /api/leave-requests/{id}/attachment` via `ApiClient` (Bearer Token).
/// - Untuk gambar: menampilkan `Image.memory` dalam `InteractiveViewer` (zoom & pan).
/// - Untuk PDF: merender halaman secara privat di perangkat Android (`PdfRenderer`) dalam `InteractiveViewer`.
/// - Tombol Unduh memanggil `GET /api/leave-requests/{id}/attachment?download=1`.
class LeaveAttachmentPreviewPage extends StatefulWidget {
  final LeaveRequestModel item;
  final LeaveRequestService service;
  final LeaveAttachmentSaver? attachmentSaver;
  final PdfPagesRenderer? pdfPagesRenderer;

  const LeaveAttachmentPreviewPage({
    super.key,
    required this.item,
    required this.service,
    this.attachmentSaver,
    this.pdfPagesRenderer,
  });

  @override
  State<LeaveAttachmentPreviewPage> createState() =>
      _LeaveAttachmentPreviewPageState();
}

class _LeaveAttachmentPreviewPageState
    extends State<LeaveAttachmentPreviewPage> {
  bool _isLoading = true;
  String _loadingLabel = 'Memuat lampiran secara aman...';
  bool _isDownloading = false;

  LeaveAttachmentFile? _file;
  PdfRenderOutput? _pdfOutput;
  String? _errorTitle;
  String? _errorMessage;
  int? _errorStatusCode;
  bool _pdfRenderFailed = false;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    setState(() {
      _isLoading = true;
      _loadingLabel = 'Memuat lampiran secara aman...';
      _file = null;
      _pdfOutput = null;
      _errorTitle = null;
      _errorMessage = null;
      _errorStatusCode = null;
      _pdfRenderFailed = false;
    });

    final result = await widget.service.fetchAttachment(
      widget.item.idLeaveRequest,
      download: false,
      fallbackFileName: widget.item.attachmentFileName,
    );

    if (!mounted) return;

    if (!result.isSuccess || result.file == null) {
      setState(() {
        _isLoading = false;
        _errorStatusCode = result.statusCode;
        _errorTitle = _resolveErrorTitle(result);
        _errorMessage = result.message;
      });
      return;
    }

    final file = result.file!;
    if (file.isPdf) {
      setState(() {
        _file = file;
        _loadingLabel = 'Merender halaman dokumen PDF...';
      });
      try {
        final renderer = widget.pdfPagesRenderer ?? PdfPreviewRenderer.render;
        final rendered = await renderer(file.bytes);
        if (!mounted) return;
        setState(() {
          _pdfOutput = rendered;
          _isLoading = false;
        });
      } on PdfRenderException catch (e) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _pdfRenderFailed = true;
          _errorTitle = 'Pratinjau PDF Tidak Tersedia';
          _errorMessage = e.message;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _pdfRenderFailed = true;
          _errorTitle = 'Pratinjau PDF Tidak Tersedia';
          _errorMessage = 'Gagal menampilkan pratinjau PDF. Silakan gunakan tombol Unduh Lampiran untuk menyimpan dokumen.';
        });
      }
      return;
    }

    setState(() {
      _file = file;
      _isLoading = false;
    });
  }

  String _resolveErrorTitle(LeaveAttachmentResult result) {
    if (result.isUnauthorized) return 'Sesi Tidak Valid (401)';
    if (result.isForbidden) return 'Akses Ditolak (403)';
    if (result.isNotFound) return 'Lampiran Tidak Ditemukan (404)';
    if (result.isUnsupportedMediaType) return 'Format Tidak Didukung (415)';
    if ((result.statusCode ?? 0) >= 500) return 'Gangguan Server';
    return 'Gagal Memuat Lampiran';
  }

  Future<void> _handleDownload() async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);

    final result = await widget.service.fetchAttachment(
      widget.item.idLeaveRequest,
      download: true,
      fallbackFileName: _file?.filename ?? widget.item.attachmentFileName,
    );

    if (!mounted) return;

    if (!result.isSuccess || result.file == null) {
      setState(() => _isDownloading = false);
      _showSnackBar(result.message, isError: true);
      return;
    }

    try {
      final saver =
          widget.attachmentSaver ?? LeaveRequestService.saveAttachmentFile;
      final savedLocation = await saver(result.file!);
      if (!mounted) return;
      setState(() => _isDownloading = false);

      if (savedLocation == null || savedLocation.trim().isEmpty) {
        _showSnackBar('Penyimpanan lampiran dibatalkan.', isError: false);
        return;
      }

      _showSnackBar(
        'Lampiran "${result.file!.filename}" berhasil disimpan.',
        isError: false,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isDownloading = false);
      _showSnackBar(
        'Gagal menyimpan file lampiran ke perangkat.',
        isError: true,
      );
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.danger : AppColors.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleText = _file?.filename ?? widget.item.attachmentFileName;
    final typeText = _file?.fileTypeLabel ?? widget.item.attachmentTypeLabel;
    final subtitleText = _file != null
        ? '$typeText • ${_file!.formattedSize}'
        : typeText;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.textPrimary,
        leading: IconButton(
          key: const Key('btn_close_attachment_preview'),
          tooltip: 'Tutup',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titleText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              subtitleText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              key: const Key('btn_download_in_preview'),
              onPressed: _isDownloading ? null : _handleDownload,
              icon: _isDownloading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 18),
              label: const Text('Unduh'),
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: AppColors.border),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: AppColors.primary),
              const SizedBox(height: 16),
              Text(
                _loadingLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: EnterpriseCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: _errorStatusCode == 404 || _pdfRenderFailed
                        ? AppColors.warningSoft
                        : AppColors.dangerSoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _errorStatusCode == 401 || _errorStatusCode == 403
                        ? Icons.lock_outline_rounded
                        : _errorStatusCode == 415
                        ? Icons.broken_image_outlined
                        : Icons.description_outlined,
                    color: _errorStatusCode == 404 || _pdfRenderFailed
                        ? AppColors.warning
                        : AppColors.danger,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _errorTitle ?? 'Gagal Memuat Lampiran',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    if (_pdfRenderFailed)
                      FilledButton.icon(
                        onPressed: _isDownloading ? null : _handleDownload,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Unduh Lampiran'),
                      ),
                    OutlinedButton.icon(
                      onPressed: _loadPreview,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Coba Lagi'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Tutup'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final file = _file;
    if (file == null) {
      return const SizedBox.shrink();
    }

    if (file.isImage) {
      return _buildImagePreview(file);
    }

    if (file.isPdf && _pdfOutput != null) {
      return _buildPdfPreview(file, _pdfOutput!);
    }

    return const SizedBox.shrink();
  }

  Widget _buildImagePreview(LeaveAttachmentFile file) {
    return Column(
      children: [
        Expanded(
          child: Container(
            width: double.infinity,
            color: const Color(0xFF0F172A),
            child: InteractiveViewer(
              key: const Key('attachment_image_viewer'),
              minScale: 0.8,
              maxScale: 5.0,
              child: Center(
                child: Image.memory(
                  file.bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white70,
                          size: 42,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Gambar tidak dapat didekode. Coba unduh lampiran.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        _buildBottomInfoBar(
          leadingLabel: 'Cubit atau geser gambar untuk memperbesar',
          badgeLabel: file.fileTypeLabel,
        ),
      ],
    );
  }

  Widget _buildPdfPreview(LeaveAttachmentFile file, PdfRenderOutput pdf) {
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            key: const Key('attachment_pdf_pages_list'),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            itemCount: pdf.pages.length + (pdf.isTruncated ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              if (index == pdf.pages.length) {
                return EnterpriseCard(
                  color: AppColors.infoSoft,
                  borderColor: AppColors.infoBorder,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: AppColors.info,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Menampilkan ${pdf.pages.length} dari ${pdf.totalPages} halaman. '
                          'Gunakan tombol Unduh untuk membaca seluruh dokumen.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return EnterpriseCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        EnterprisePillBadge(
                          label: 'Halaman ${index + 1} / ${pdf.totalPages}',
                          backgroundColor: AppColors.infoSoft,
                          foregroundColor: AppColors.info,
                          borderColor: AppColors.infoBorder,
                        ),
                        const Spacer(),
                        const Text(
                          'Cubit untuk zoom',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 4.0,
                          child: Image.memory(
                            pdf.pages[index],
                            fit: BoxFit.fitWidth,
                            errorBuilder: (_, _, _) => const Padding(
                              padding: EdgeInsets.all(20),
                              child: Text(
                                'Halaman PDF gagal ditampilkan.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        _buildBottomInfoBar(
          leadingLabel: '${pdf.totalPages} halaman • ${file.formattedSize}',
          badgeLabel: file.fileTypeLabel,
        ),
      ],
    );
  }

  Widget _buildBottomInfoBar({
    required String leadingLabel,
    required String badgeLabel,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Text(
                leadingLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            EnterprisePillBadge(
              label: badgeLabel,
              backgroundColor: AppColors.primarySoft,
              foregroundColor: AppColors.primary,
              borderColor: AppColors.primaryBorder,
            ),
          ],
        ),
      ),
    );
  }
}
