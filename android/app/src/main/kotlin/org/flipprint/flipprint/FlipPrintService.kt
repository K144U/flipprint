package org.flipprint.flipprint

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.ParcelFileDescriptor
import android.print.PrintAttributes
import android.print.PrinterCapabilitiesInfo
import android.print.PrinterId
import android.print.PrinterInfo
import android.printservice.PrintJob
import android.printservice.PrintService
import android.printservice.PrinterDiscoverySession
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

/**
 * Virtual Android PrintService that exposes "FlipPrint (Manual Duplex)" right
 * inside Android's system Print dialog (from Google Drive, Chrome, Gmail,
 * WhatsApp PDF viewer, etc.).
 *
 * When selected, FlipPrint receives the rendered PDF from Android, saves it to
 * private app cache, and hands it off to MainActivity for guided 2-pass manual
 * duplex printing onto any real printer.
 */
class FlipPrintService : PrintService() {

    companion object {
        private const val VIRTUAL_PRINTER_LOCAL_ID = "flipprint_virtual_duplex"
        private const val NOTIFICATION_CHANNEL_ID = "flipprint_incoming_job"
        private const val NOTIFICATION_ID = 4201
    }

    override fun onCreatePrinterDiscoverySession(): PrinterDiscoverySession {
        return FlipPrintDiscoverySession(this)
    }

    override fun onRequestCancelPrintJob(printJob: PrintJob) {
        printJob.cancel()
    }

    override fun onPrintJobQueued(printJob: PrintJob) {
        if (!printJob.isQueued) return
        printJob.start()

        val dataPfd: ParcelFileDescriptor? = printJob.document.data
        if (dataPfd == null) {
            printJob.fail("No PDF data received from printing app.")
            return
        }

        val rawLabel = printJob.info.label?.takeIf { it.isNotBlank() }
            ?: printJob.document.info?.name?.takeIf { it.isNotBlank() }
            ?: "Document.pdf"
        val displayName = if (rawLabel.endsWith(".pdf", ignoreCase = true)) {
            rawLabel
        } else {
            "$rawLabel.pdf"
        }

        val incomingDir = File(cacheDir, "incoming").apply { mkdirs() }
        val safeName = "printjob_${System.currentTimeMillis()}.pdf"
        val outFile = File(incomingDir, safeName)

        try {
            FileInputStream(dataPfd.fileDescriptor).use { input ->
                FileOutputStream(outFile).use { output ->
                    input.copyTo(output, bufferSize = 16 * 1024)
                    output.flush()
                }
            }
            dataPfd.close()
        } catch (e: Exception) {
            try {
                dataPfd.close()
            } catch (_: Exception) {
            }
            printJob.fail("Could not read PDF: ${e.localizedMessage}")
            return
        }

        printJob.complete()

        val launchIntent = Intent(this, MainActivity::class.java).apply {
            action = MainActivity.ACTION_FLIPPRINT_JOB
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(MainActivity.EXTRA_PDF_PATH, outFile.absolutePath)
            putExtra(MainActivity.EXTRA_PDF_NAME, displayName)
            putExtra(MainActivity.EXTRA_SOURCE, "print_service")
        }

        // Always post a crisp tap-to-open notification (guarantees reliability
        // on Android 12-16 devices that restrict background service launches).
        showReadyNotification(launchIntent, displayName)

        // Also attempt immediate foreground launch when Android permits it.
        try {
            startActivity(launchIntent)
        } catch (_: Exception) {
            // User can tap the heads-up notification posted above.
        }
    }

    private fun showReadyNotification(launchIntent: Intent, displayName: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                NOTIFICATION_CHANNEL_ID,
                "FlipPrint Print Jobs",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Opens FlipPrint when a document is sent from the Print menu."
            }
            manager.createNotificationChannel(channel)
        }

        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getActivity(
            this,
            NOTIFICATION_ID,
            launchIntent,
            pendingFlags,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, NOTIFICATION_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("FlipPrint Ready for 2-Sided Print")
            .setContentText("Tap to split & print \"$displayName\"")
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
            .build()

        try {
            manager.notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted yet; direct launch still attempted.
        }
    }

    private class FlipPrintDiscoverySession(
        private val service: FlipPrintService,
    ) : PrinterDiscoverySession() {

        private val virtualPrinterId: PrinterId =
            service.generatePrinterId(VIRTUAL_PRINTER_LOCAL_ID)

        private fun buildPrinterInfo(): PrinterInfo {
            val capabilities = PrinterCapabilitiesInfo.Builder(virtualPrinterId)
                .addMediaSize(PrintAttributes.MediaSize.ISO_A4, true)
                .addMediaSize(PrintAttributes.MediaSize.NA_LETTER, false)
                .addMediaSize(PrintAttributes.MediaSize.NA_LEGAL, false)
                .addMediaSize(PrintAttributes.MediaSize.ISO_A5, false)
                .addResolution(
                    PrintAttributes.Resolution("300dpi", "300 DPI", 300, 300),
                    true,
                )
                .addResolution(
                    PrintAttributes.Resolution("600dpi", "600 DPI", 600, 600),
                    false,
                )
                .setColorModes(
                    PrintAttributes.COLOR_MODE_COLOR or PrintAttributes.COLOR_MODE_MONOCHROME,
                    PrintAttributes.COLOR_MODE_COLOR,
                )
                .setMinMargins(PrintAttributes.Margins.NO_MARGINS)
                .build()

            return PrinterInfo.Builder(
                virtualPrinterId,
                "FlipPrint (Manual Duplex)",
                PrinterInfo.STATUS_IDLE,
            )
                .setDescription("Guided 2-sided printing on any single-sided printer")
                .setCapabilities(capabilities)
                .build()
        }

        override fun onStartPrinterDiscovery(priorityList: MutableList<PrinterId>) {
            addPrinters(listOf(buildPrinterInfo()))
        }

        override fun onStopPrinterDiscovery() {}

        override fun onValidatePrinters(printerIds: MutableList<PrinterId>) {
            if (printerIds.contains(virtualPrinterId)) {
                addPrinters(listOf(buildPrinterInfo()))
            }
        }

        override fun onStartPrinterStateTracking(printerId: PrinterId) {
            if (printerId == virtualPrinterId) {
                addPrinters(listOf(buildPrinterInfo()))
            }
        }

        override fun onStopPrinterStateTracking(printerId: PrinterId) {}

        override fun onDestroy() {}
    }
}
