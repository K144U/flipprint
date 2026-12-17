package org.flipprint.flipprint

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean

data class PageSpec(
    val sourceIndex: Int?,
    val rotation: Int,
)

/**
 * Lossless vector PDF inspection, splitting, reordering, rotation, blank-page
 * padding, and thumbnail rendering on Android.
 *
 * Uses Apache 2.0 PDFBox-Android (pure JVM) for lossless vector manipulation
 * and Android's built-in PdfRenderer for fast page previews.
 */
object PdfDuplexEngine {
    private val initialized = AtomicBoolean(false)

    private fun ensureInitialized(context: Context) {
        if (initialized.compareAndSet(false, true)) {
            PDFBoxResourceLoader.init(context.applicationContext)
        }
    }

    fun inspectPdf(context: Context, filePath: String): Map<String, Any> {
        ensureInitialized(context)
        val file = File(filePath)
        if (!file.exists() || !file.canRead()) {
            throw IllegalArgumentException("PDF file does not exist or cannot be read: $filePath")
        }

        return try {
            PDDocument.load(file).use { doc ->
                mapOf(
                    "displayName" to file.name,
                    "pageCount" to doc.numberOfPages,
                    "fileSizeBytes" to file.length(),
                    "isEncrypted" to doc.isEncrypted,
                )
            }
        } catch (_: InvalidPasswordException) {
            mapOf(
                "displayName" to file.name,
                "pageCount" to 0,
                "fileSizeBytes" to file.length(),
                "isEncrypted" to true,
            )
        }
    }

    fun buildPassPdf(
        context: Context,
        sourcePath: String,
        outputPath: String,
        pages: List<PageSpec>,
    ): String {
        ensureInitialized(context)
        val sourceFile = File(sourcePath)
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()

        PDDocument.load(sourceFile).use { sourceDoc ->
            val defaultBox: PDRectangle = if (sourceDoc.numberOfPages > 0) {
                sourceDoc.getPage(0).mediaBox ?: PDRectangle.A4
            } else {
                PDRectangle.A4
            }

            PDDocument().use { outputDoc ->
                for (spec in pages) {
                    val idx = spec.sourceIndex
                    if (idx == null) {
                        // Intentional blank page matching the document's page size
                        outputDoc.addPage(PDPage(defaultBox))
                    } else {
                        if (idx < 0 || idx >= sourceDoc.numberOfPages) {
                            throw IndexOutOfBoundsException(
                                "Page index $idx out of bounds (total=${sourceDoc.numberOfPages})"
                            )
                        }
                        val sourcePage = sourceDoc.getPage(idx)
                        val imported = outputDoc.importPage(sourcePage)
                        if (spec.rotation != 0) {
                            val combined = ((imported.rotation + spec.rotation) % 360 + 360) % 360
                            imported.rotation = combined
                        }
                    }
                }
                outputDoc.save(outputFile)
            }
        }

        return outputFile.absolutePath
    }

    fun renderThumbnail(filePath: String, pageIndex: Int, maxWidth: Int): ByteArray? {
        val file = File(filePath)
        if (!file.exists()) return null

        val pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        pfd.use { descriptor ->
            PdfRenderer(descriptor).use { renderer ->
                if (pageIndex < 0 || pageIndex >= renderer.pageCount) return null
                renderer.openPage(pageIndex).use { page ->
                    val targetWidth = maxWidth.coerceIn(80, 1024)
                    val scale = targetWidth.toFloat() / page.width.coerceAtLeast(1)
                    val targetHeight = (page.height * scale).toInt().coerceAtLeast(1)

                    val bitmap = Bitmap.createBitmap(
                        targetWidth,
                        targetHeight,
                        Bitmap.Config.ARGB_8888,
                    )
                    try {
                        val canvas = Canvas(bitmap)
                        canvas.drawColor(Color.WHITE)
                        page.render(
                            bitmap,
                            null,
                            null,
                            PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY,
                        )
                        val out = ByteArrayOutputStream()
                        bitmap.compress(Bitmap.CompressFormat.PNG, 90, out)
                        return out.toByteArray()
                    } finally {
                        bitmap.recycle()
                    }
                }
            }
        }
    }
}
