package org.flipprint.flipprint

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.print.PrintAttributes
import android.print.PrintManager
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    companion object {
        const val METHOD_CHANNEL = "org.flipprint.flipprint/duplex"
        const val INCOMING_EVENT_CHANNEL = "org.flipprint.flipprint/incoming_pdf"

        const val ACTION_FLIPPRINT_JOB = "org.flipprint.flipprint.ACTION_PRINT_JOB"
        const val EXTRA_PDF_PATH = "extra_pdf_path"
        const val EXTRA_PDF_NAME = "extra_pdf_name"
        const val EXTRA_SOURCE = "extra_source"
    }

    private val worker = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var eventSink: EventChannel.EventSink? = null
    private var pendingIncomingPdf: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                handleMethodCall(call, result)
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, INCOMING_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "consumeInitialIncomingPdf" -> {
                val payload = pendingIncomingPdf
                pendingIncomingPdf = null
                result.success(payload)
            }

            "inspectPdf" -> {
                val filePath = call.argument<String>("filePath")
                if (filePath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "filePath is required", null)
                    return
                }
                worker.execute {
                    try {
                        val metadata = PdfDuplexEngine.inspectPdf(applicationContext, filePath)
                        mainHandler.post { result.success(metadata) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("INSPECT_ERROR", e.localizedMessage ?: "Failed to inspect PDF", null)
                        }
                    }
                }
            }

            "renderThumbnail" -> {
                val filePath = call.argument<String>("filePath")
                val pageIndex = call.argument<Int>("pageIndex") ?: 0
                val maxWidth = call.argument<Int>("maxWidth") ?: 360
                if (filePath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "filePath is required", null)
                    return
                }
                worker.execute {
                    try {
                        val bytes = PdfDuplexEngine.renderThumbnail(filePath, pageIndex, maxWidth)
                        mainHandler.post { result.success(bytes) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("RENDER_ERROR", e.localizedMessage ?: "Failed to render page", null)
                        }
                    }
                }
            }

            "buildPassPdf" -> {
                val sourcePath = call.argument<String>("sourcePath")
                val outputPath = call.argument<String>("outputPath")
                val rawPages = call.argument<List<Map<String, Any?>>>("pages")
                if (sourcePath.isNullOrBlank() || outputPath.isNullOrBlank() || rawPages == null) {
                    result.error("INVALID_ARGS", "sourcePath, outputPath, and pages are required", null)
                    return
                }
                val specs = rawPages.map { item ->
                    val idxNum = item["sourceIndex"] as? Number
                    val rotNum = item["rotation"] as? Number
                    PageSpec(
                        sourceIndex = idxNum?.toInt(),
                        rotation = rotNum?.toInt() ?: 0,
                    )
                }
                worker.execute {
                    try {
                        val path = PdfDuplexEngine.buildPassPdf(
                            applicationContext,
                            sourcePath,
                            outputPath,
                            specs,
                        )
                        mainHandler.post { result.success(path) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("BUILD_ERROR", e.localizedMessage ?: "Failed to build pass PDF", null)
                        }
                    }
                }
            }

            "buildImposedPassPdf" -> {
                val sourcePath = call.argument<String>("sourcePath")
                val outputPath = call.argument<String>("outputPath")
                val rawSides = call.argument<List<Map<String, Any?>>>("sides")
                val autoAlign = call.argument<Boolean>("autoAlignLandscape") ?: false
                if (sourcePath.isNullOrBlank() || outputPath.isNullOrBlank() || rawSides == null) {
                    result.error("INVALID_ARGS", "sourcePath, outputPath, and sides are required", null)
                    return
                }
                val specs = rawSides.map { item ->
                    ImposedSideSpec(
                        leftSourceIndex = (item["leftSourceIndex"] as? Number)?.toInt(),
                        rightSourceIndex = (item["rightSourceIndex"] as? Number)?.toInt(),
                        isTwoPageSide = (item["isTwoPageSide"] as? Boolean) ?: false,
                        rotation = (item["rotation"] as? Number)?.toInt() ?: 0,
                        drawFoldMarks = (item["drawFoldMarks"] as? Boolean) ?: false,
                    )
                }
                worker.execute {
                    try {
                        val path = PdfDuplexEngine.buildImposedPassPdf(
                            applicationContext,
                            sourcePath,
                            outputPath,
                            specs,
                            autoAlign,
                        )
                        mainHandler.post { result.success(path) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("BUILD_ERROR", e.localizedMessage ?: "Failed to impose pass PDF", null)
                        }
                    }
                }
            }

            "printPdf" -> {
                val pdfPath = call.argument<String>("pdfPath")
                val jobName = call.argument<String>("jobName") ?: "FlipPrint Document"
                if (pdfPath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "pdfPath is required", null)
                    return
                }
                val file = File(pdfPath)
                if (!file.exists()) {
                    result.error("FILE_NOT_FOUND", "Generated PDF not found at $pdfPath", null)
                    return
                }
                try {
                    val printManager = getSystemService(Context.PRINT_SERVICE) as PrintManager
                    val adapter = PdfFilePrintDocumentAdapter(file, jobName)
                    val attributes = PrintAttributes.Builder()
                        .setDuplexMode(PrintAttributes.DUPLEX_MODE_NONE)
                        .build()
                    printManager.print(jobName, adapter, attributes)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("PRINT_ERROR", e.localizedMessage ?: "Could not open system print dialog", null)
                }
            }

            "openPrintSettings" -> {
                try {
                    startActivity(Intent(Settings.ACTION_PRINT_SETTINGS))
                    result.success(true)
                } catch (e: Exception) {
                    result.error("SETTINGS_ERROR", e.localizedMessage, null)
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null) return
        val mime = intent.type ?: ""

        when (intent.action) {
            ACTION_FLIPPRINT_JOB -> {
                val path = intent.getStringExtra(EXTRA_PDF_PATH) ?: return
                val name = intent.getStringExtra(EXTRA_PDF_NAME) ?: File(path).name
                val source = intent.getStringExtra(EXTRA_SOURCE) ?: "print_service"
                dispatchIncomingPdf(path, name, source)
            }

            Intent.ACTION_VIEW -> {
                val uri = intent.data ?: return
                copyUriToCacheAndDispatch(uri, "view")
            }

            Intent.ACTION_SEND -> {
                val uri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
                if (uri != null) {
                    if (mime.startsWith("image/")) {
                        convertImageUrisToPdfAndDispatch(listOf(uri), "share_photos")
                    } else {
                        copyUriToCacheAndDispatch(uri, "share")
                    }
                }
            }

            Intent.ACTION_SEND_MULTIPLE -> {
                val uris: List<Uri>? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
                }
                if (!uris.isNullOrEmpty() && mime.startsWith("image/")) {
                    convertImageUrisToPdfAndDispatch(uris, "share_photos")
                }
            }
        }
    }

    private fun convertImageUrisToPdfAndDispatch(uris: List<Uri>, source: String) {
        worker.execute {
            val tempImages = mutableListOf<File>()
            try {
                val incomingDir = File(cacheDir, "incoming").apply { mkdirs() }
                for ((idx, uri) in uris.withIndex()) {
                    val imgFile = File(incomingDir, "img_${System.currentTimeMillis()}_$idx.tmp")
                    contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(imgFile).use { output ->
                            input.copyTo(output, bufferSize = 16 * 1024)
                            output.flush()
                        }
                    }
                    if (imgFile.exists() && imgFile.length() > 0) {
                        tempImages.add(imgFile)
                    }
                }
                if (tempImages.isEmpty()) return@execute

                val pdfOut = File(incomingDir, "photos_${System.currentTimeMillis()}.pdf")
                PdfDuplexEngine.imagesToPdf(applicationContext, tempImages, pdfOut.absolutePath)

                val label = if (tempImages.size == 1) {
                    "Shared Photo.pdf"
                } else {
                    "Shared Photos (${tempImages.size} pages).pdf"
                }
                mainHandler.post {
                    dispatchIncomingPdf(pdfOut.absolutePath, label, source)
                }
            } catch (_: Exception) {
                // Ignore unreadable shared image safely
            } finally {
                tempImages.forEach { it.delete() }
            }
        }
    }

    private fun copyUriToCacheAndDispatch(uri: Uri, source: String) {
        val displayName = resolveDisplayName(uri)
        worker.execute {
            try {
                val incomingDir = File(cacheDir, "incoming").apply { mkdirs() }
                val outFile = File(incomingDir, "shared_${System.currentTimeMillis()}.pdf")
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(outFile).use { output ->
                        input.copyTo(output, bufferSize = 16 * 1024)
                        output.flush()
                    }
                } ?: return@execute

                mainHandler.post {
                    dispatchIncomingPdf(outFile.absolutePath, displayName, source)
                }
            } catch (_: Exception) {
                // Ignore unreadable external URI safely
            }
        }
    }

    private fun dispatchIncomingPdf(path: String, displayName: String, source: String) {
        val payload = mapOf(
            "filePath" to path,
            "displayName" to displayName,
            "source" to source,
        )
        val sink = eventSink
        if (sink != null) {
            sink.success(payload)
        } else {
            pendingIncomingPdf = payload
        }
    }

    private fun resolveDisplayName(uri: Uri): String {
        if (uri.scheme == "content") {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val name = cursor.getString(0)
                        if (!name.isNullOrBlank()) return name
                    }
                }
        }
        return uri.lastPathSegment?.substringAfterLast('/')?.takeIf { it.isNotBlank() }
            ?: "Document.pdf"
    }
}
