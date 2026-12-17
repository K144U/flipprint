package org.flipprint.flipprint

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.multipdf.LayerUtility
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import com.tom_roush.pdfbox.pdmodel.graphics.image.JPEGFactory
import com.tom_roush.pdfbox.util.Matrix
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.min

data class PageSpec(
    val sourceIndex: Int?,
    val rotation: Int,
)

data class ImposedSideSpec(
    val leftSourceIndex: Int?,
    val rightSourceIndex: Int?,
    val isTwoPageSide: Boolean,
    val rotation: Int,
    val drawFoldMarks: Boolean,
)

/**
 * Lossless vector PDF inspection, splitting, 2-Up / Booklet imposition,
 * mixed-orientation normalization, image-to-PDF conversion, and thumbnail
 * rendering on Android.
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
                var hasPortrait = false
                var hasLandscape = false
                for (i in 0 until doc.numberOfPages) {
                    val page = doc.getPage(i)
                    val box = page.cropBox ?: page.mediaBox ?: PDRectangle.A4
                    val rot = ((page.rotation % 360) + 360) % 360
                    val w = if (rot == 90 || rot == 270) box.height else box.width
                    val h = if (rot == 90 || rot == 270) box.width else box.height
                    if (w > h * 1.05f) hasLandscape = true else hasPortrait = true
                }
                mapOf(
                    "displayName" to file.name,
                    "pageCount" to doc.numberOfPages,
                    "fileSizeBytes" to file.length(),
                    "isEncrypted" to doc.isEncrypted,
                    "hasMixedOrientations" to (hasPortrait && hasLandscape),
                )
            }
        } catch (_: InvalidPasswordException) {
            mapOf(
                "displayName" to file.name,
                "pageCount" to 0,
                "fileSizeBytes" to file.length(),
                "isEncrypted" to true,
                "hasMixedOrientations" to false,
            )
        }
    }

    fun buildPassPdf(
        context: Context,
        sourcePath: String,
        outputPath: String,
        pages: List<PageSpec>,
    ): String {
        val sides = pages.map {
            ImposedSideSpec(
                leftSourceIndex = it.sourceIndex,
                rightSourceIndex = null,
                isTwoPageSide = false,
                rotation = it.rotation,
                drawFoldMarks = false,
            )
        }
        return buildImposedPassPdf(
            context = context,
            sourcePath = sourcePath,
            outputPath = outputPath,
            sides = sides,
            autoAlignLandscape = false,
        )
    }

    fun buildImposedPassPdf(
        context: Context,
        sourcePath: String,
        outputPath: String,
        sides: List<ImposedSideSpec>,
        autoAlignLandscape: Boolean,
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
            val landscapeA4 = PDRectangle(PDRectangle.A4.height, PDRectangle.A4.width)

            PDDocument().use { outputDoc ->
                val layerUtility = LayerUtility(outputDoc)

                for (spec in sides) {
                    if (!spec.isTwoPageSide) {
                        val idx = spec.leftSourceIndex
                        if (idx == null) {
                            outputDoc.addPage(PDPage(defaultBox))
                        } else {
                            if (idx < 0 || idx >= sourceDoc.numberOfPages) {
                                throw IndexOutOfBoundsException("Page index $idx out of bounds")
                            }
                            val sourcePage = sourceDoc.getPage(idx)
                            val imported = outputDoc.importPage(sourcePage)
                            var extraRot = spec.rotation
                            if (autoAlignLandscape) {
                                val box = imported.cropBox ?: imported.mediaBox ?: PDRectangle.A4
                                val curRot = ((imported.rotation % 360) + 360) % 360
                                val effW = if (curRot == 90 || curRot == 270) box.height else box.width
                                val effH = if (curRot == 90 || curRot == 270) box.width else box.height
                                if (effW > effH * 1.05f) {
                                    extraRot += 90
                                }
                            }
                            if (extraRot != 0) {
                                imported.rotation = ((imported.rotation + extraRot) % 360 + 360) % 360
                            }
                        }
                    } else {
                        // 2-Up or Saddle-Stitch Booklet: lossless vector Form XObjects side-by-side!
                        val outPage = PDPage(landscapeA4)
                        outputDoc.addPage(outPage)

                        val sheetW = landscapeA4.width
                        val sheetH = landscapeA4.height
                        val margin = 16f
                        val gutter = 14f
                        val slotW = (sheetW - margin * 2 - gutter) / 2f
                        val slotH = sheetH - margin * 2

                        PDPageContentStream(outputDoc, outPage).use { cs ->
                            fun drawSlot(srcIndex: Int?, slotX: Float) {
                                if (srcIndex == null) return
                                if (srcIndex < 0 || srcIndex >= sourceDoc.numberOfPages) return
                                val form = layerUtility.importPageAsForm(sourceDoc, srcIndex)
                                val bbox = form.bBox ?: PDRectangle.A4
                                val srcW = bbox.width.coerceAtLeast(1f)
                                val srcH = bbox.height.coerceAtLeast(1f)

                                val scale = min(slotW / srcW, slotH / srcH)
                                val drawW = srcW * scale
                                val drawH = srcH * scale
                                val dx = slotX + (slotW - drawW) / 2f - bbox.lowerLeftX * scale
                                val dy = margin + (slotH - drawH) / 2f - bbox.lowerLeftY * scale

                                cs.saveGraphicsState()
                                cs.transform(Matrix(scale, 0f, 0f, scale, dx, dy))
                                cs.drawForm(form)
                                cs.restoreGraphicsState()
                            }

                            drawSlot(spec.leftSourceIndex, margin)
                            drawSlot(spec.rightSourceIndex, margin + slotW + gutter)

                            if (spec.drawFoldMarks) {
                                val midX = sheetW / 2f
                                cs.setStrokingColor(180, 180, 180)
                                cs.setLineWidth(0.7f)
                                cs.moveTo(midX, 6f)
                                cs.lineTo(midX, 16f)
                                cs.moveTo(midX, sheetH - 16f)
                                cs.lineTo(midX, sheetH - 6f)
                                cs.stroke()
                            }
                        }

                        if (spec.rotation != 0) {
                            outPage.rotation = ((spec.rotation % 360) + 360) % 360
                        }
                    }
                }
                outputDoc.save(outputFile)
            }
        }

        return outputFile.absolutePath
    }

    /**
     * Converts 1 or more shared photos (from WhatsApp / Gallery) into a clean
     * A4 multi-page PDF safely without out-of-memory errors.
     */
    fun imagesToPdf(
        context: Context,
        imageFiles: List<File>,
        outputPath: String,
    ): String {
        ensureInitialized(context)
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()

        PDDocument().use { doc ->
            for (imgFile in imageFiles) {
                val bitmap = decodeScaledBitmap(imgFile, maxDimension = 1800) ?: continue
                try {
                    val isLandscape = bitmap.width > bitmap.height
                    val pageBox = if (isLandscape) {
                        PDRectangle(PDRectangle.A4.height, PDRectangle.A4.width)
                    } else {
                        PDRectangle.A4
                    }
                    val page = PDPage(pageBox)
                    doc.addPage(page)

                    val pdImage = JPEGFactory.createFromImage(doc, bitmap, 0.88f)
                    val margin = 24f
                    val availW = pageBox.width - margin * 2
                    val availH = pageBox.height - margin * 2
                    val scale = min(
                        availW / bitmap.width.coerceAtLeast(1),
                        availH / bitmap.height.coerceAtLeast(1),
                    )
                    val drawW = bitmap.width * scale
                    val drawH = bitmap.height * scale
                    val dx = (pageBox.width - drawW) / 2f
                    val dy = (pageBox.height - drawH) / 2f

                    PDPageContentStream(doc, page).use { cs ->
                        cs.drawImage(pdImage, dx, dy, drawW, drawH)
                    }
                } finally {
                    bitmap.recycle()
                }
            }
            if (doc.numberOfPages == 0) {
                throw IllegalArgumentException("No readable images found to convert to PDF.")
            }
            doc.save(outputFile)
        }
        return outputFile.absolutePath
    }

    private fun decodeScaledBitmap(file: File, maxDimension: Int): Bitmap? {
        val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, boundsOpts)
        if (boundsOpts.outWidth <= 0 || boundsOpts.outHeight <= 0) return null

        var sample = 1
        while (boundsOpts.outWidth / sample > maxDimension * 2 ||
            boundsOpts.outHeight / sample > maxDimension * 2
        ) {
            sample *= 2
        }
        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.RGB_565
        }
        return BitmapFactory.decodeFile(file.absolutePath, decodeOpts)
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
