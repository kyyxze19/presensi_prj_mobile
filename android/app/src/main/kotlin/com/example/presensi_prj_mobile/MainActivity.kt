package com.example.presensi_prj_mobile

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    companion object {
        private const val PDF_CHANNEL = "presensi_prj/pdf_renderer"
        private const val DEFAULT_MAX_PAGES = 20
        private const val DEFAULT_TARGET_WIDTH = 1440
        private const val MAX_BITMAP_HEIGHT = 2400
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PDF_CHANNEL
        ).setMethodCallHandler { call, result ->
            if (call.method == "renderPdfPages") {
                val bytes = call.argument<ByteArray>("bytes")
                val maxPages = call.argument<Int>("maxPages") ?: DEFAULT_MAX_PAGES
                val targetWidth = call.argument<Int>("targetWidth") ?: DEFAULT_TARGET_WIDTH

                if (bytes == null || bytes.isEmpty()) {
                    result.error(
                        "PDF_EMPTY",
                        "Data dokumen PDF kosong atau tidak valid.",
                        null
                    )
                    return@setMethodCallHandler
                }

                renderPdfInBackground(bytes, maxPages, targetWidth, result)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun renderPdfInBackground(
        bytes: ByteArray,
        maxPages: Int,
        targetWidth: Int,
        result: MethodChannel.Result
    ) {
        val mainHandler = Handler(Looper.getMainLooper())
        Thread {
            var tempFile: File? = null
            var fileDescriptor: ParcelFileDescriptor? = null
            var pdfRenderer: PdfRenderer? = null

            try {
                // Simpan sementara hanya di cache privat aplikasi dan hapus di finally.
                tempFile = File.createTempFile("leave_pdf_preview_", ".pdf", applicationContext.cacheDir)
                tempFile.writeBytes(bytes)

                fileDescriptor = ParcelFileDescriptor.open(
                    tempFile,
                    ParcelFileDescriptor.MODE_READ_ONLY
                )
                pdfRenderer = PdfRenderer(fileDescriptor)

                val totalPages = pdfRenderer.pageCount
                if (totalPages <= 0) {
                    mainHandler.post {
                        result.error(
                            "PDF_NO_PAGES",
                            "Dokumen PDF tidak memiliki halaman untuk ditampilkan.",
                            null
                        )
                    }
                    return@Thread
                }

                val limit = min(totalPages, max(1, maxPages))
                val renderedPages = ArrayList<ByteArray>(limit)

                for (index in 0 until limit) {
                    val page = pdfRenderer.openPage(index)
                    try {
                        val pageWidth = max(1, page.width)
                        val pageHeight = max(1, page.height)

                        var scale = targetWidth.toFloat() / pageWidth.toFloat()
                        if (scale > 2.5f) scale = 2.5f
                        if (scale < 1.0f) scale = 1.0f

                        var outWidth = max(1, (pageWidth * scale).roundToInt())
                        var outHeight = max(1, (pageHeight * scale).roundToInt())

                        if (outHeight > MAX_BITMAP_HEIGHT) {
                            val heightScale = MAX_BITMAP_HEIGHT.toFloat() / outHeight.toFloat()
                            outWidth = max(1, (outWidth * heightScale).roundToInt())
                            outHeight = MAX_BITMAP_HEIGHT
                        }

                        val bitmap = Bitmap.createBitmap(
                            outWidth,
                            outHeight,
                            Bitmap.Config.ARGB_8888
                        )
                        try {
                            val canvas = Canvas(bitmap)
                            canvas.drawColor(Color.WHITE)
                            page.render(
                                bitmap,
                                null,
                                null,
                                PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY
                            )

                            val outputStream = ByteArrayOutputStream()
                            bitmap.compress(Bitmap.CompressFormat.PNG, 92, outputStream)
                            renderedPages.add(outputStream.toByteArray())
                        } finally {
                            bitmap.recycle()
                        }
                    } finally {
                        page.close()
                    }
                }

                val payload = hashMapOf<String, Any>(
                    "pages" to renderedPages,
                    "totalPages" to totalPages
                )
                mainHandler.post { result.success(payload) }
            } catch (e: SecurityException) {
                mainHandler.post {
                    result.error(
                        "PDF_PASSWORD_PROTECTED",
                        "Dokumen PDF dilindungi kata sandi dan tidak dapat dipratinjau.",
                        null
                    )
                }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error(
                        "PDF_RENDER_ERROR",
                        "Gagal membuka pratinjau PDF. Gunakan tombol Unduh Lampiran untuk menyimpan dokumen.",
                        null
                    )
                }
            } finally {
                try {
                    pdfRenderer?.close()
                } catch (_: Exception) {
                }
                try {
                    fileDescriptor?.close()
                } catch (_: Exception) {
                }
                try {
                    tempFile?.delete()
                } catch (_: Exception) {
                }
            }
        }.start()
    }
}
