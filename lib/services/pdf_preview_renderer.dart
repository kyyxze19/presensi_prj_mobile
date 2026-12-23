import 'package:flutter/services.dart';

/// Hasil render halaman dokumen PDF menjadi gambar PNG in-memory.
class PdfRenderOutput {
  final List<Uint8List> pages;
  final int totalPages;

  const PdfRenderOutput({required this.pages, required this.totalPages});

  bool get isTruncated => totalPages > pages.length;
}

/// Pengecualian khusus saat merender pratinjau dokumen PDF.
class PdfRenderException implements Exception {
  final String message;

  const PdfRenderException(this.message);

  @override
  String toString() => message;
}

/// Callback renderer halaman PDF agar dapat diinjeksi dan diuji tanpa platform channel.
typedef PdfPagesRenderer = Future<PdfRenderOutput> Function(Uint8List pdfBytes);

/// Bridge native Android (`android.graphics.pdf.PdfRenderer`) tanpa dependency tambahan.
///
/// Seluruh bytes PDF diperoleh secara terautentikasi dari `ApiClient.downloadBytes`,
/// dirender di cache privat internal lalu file sementara langsung dihapus di blok `finally`.
class PdfPreviewRenderer {
  const PdfPreviewRenderer._();

  static const MethodChannel _channel = MethodChannel(
    'presensi_prj/pdf_renderer',
  );

  static Future<PdfRenderOutput> render(
    Uint8List pdfBytes, {
    int maxPages = 20,
    int targetWidth = 1440,
  }) async {
    if (pdfBytes.isEmpty) {
      throw const PdfRenderException(
        'Data dokumen PDF kosong atau tidak valid.',
      );
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'renderPdfPages',
        <String, dynamic>{
          'bytes': pdfBytes,
          'maxPages': maxPages,
          'targetWidth': targetWidth,
        },
      );

      if (raw == null) {
        throw const PdfRenderException(
          'Tidak ada halaman PDF yang dapat ditampilkan.',
        );
      }

      final rawPages = raw['pages'];
      final pages = <Uint8List>[];
      if (rawPages is List) {
        for (final page in rawPages) {
          if (page is Uint8List) {
            pages.add(page);
          } else if (page is List<int>) {
            pages.add(Uint8List.fromList(page));
          }
        }
      }

      if (pages.isEmpty) {
        throw const PdfRenderException(
          'Dokumen PDF tidak memiliki halaman yang dapat dirender.',
        );
      }

      final rawTotal = raw['totalPages'];
      final totalPages = rawTotal is int
          ? rawTotal
          : int.tryParse(rawTotal?.toString() ?? '') ?? pages.length;

      return PdfRenderOutput(pages: pages, totalPages: totalPages);
    } on MissingPluginException {
      throw const PdfRenderException(
        'Pratinjau PDF in-app hanya tersedia di perangkat Android. '
        'Gunakan tombol Unduh Lampiran untuk menyimpan dokumen.',
      );
    } on PlatformException catch (e) {
      throw PdfRenderException(
        e.message?.trim().isNotEmpty == true ? e.message!.trim() : 'Gagal merender halaman PDF. Silakan gunakan tombol Unduh Lampiran.',
      );
    }
  }
}
