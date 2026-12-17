import 'dart:async';

import 'package:flutter/services.dart';

import '../engine/duplex_planner.dart';

/// Metadata returned by the native PDF engine (PDFBox-Android / iOS PDFKit).
class PdfDocumentInfo {
  const PdfDocumentInfo({
    required this.filePath,
    required this.displayName,
    required this.pageCount,
    required this.fileSizeBytes,
    this.isEncrypted = false,
  });

  final String filePath;
  final String displayName;
  final int pageCount;
  final int fileSizeBytes;
  final bool isEncrypted;
}

/// Incoming PDF delivered from Android Share / Open-With / Virtual PrintService
/// or iOS Share / Open-In.
class IncomingPdfEvent {
  const IncomingPdfEvent({
    required this.filePath,
    required this.displayName,
    required this.source,
  });

  final String filePath;
  final String displayName;

  /// e.g. 'print_service', 'share', 'view', 'ios_open_in'
  final String source;
}

/// Cross-platform bridge to native lossless PDF splitting, thumbnail rendering,
/// OS printing (`PrintManager` on Android, `UIPrintInteractionController` on iOS),
/// and incoming PDF intents / Android Virtual `PrintService`.
class NativeDuplexBridge {
  NativeDuplexBridge._();

  static final NativeDuplexBridge instance = NativeDuplexBridge._();

  static const MethodChannel _method =
      MethodChannel('org.flipprint.flipprint/duplex');
  static const EventChannel _incomingChannel =
      EventChannel('org.flipprint.flipprint/incoming_pdf');

  Stream<IncomingPdfEvent>? _incomingStream;

  /// Stream of PDFs arriving while the app is open (via Share, Open With, or
  /// Android's Virtual Print Service).
  Stream<IncomingPdfEvent> get incomingPdfs {
    _incomingStream ??= _incomingChannel.receiveBroadcastStream().map((event) {
      final map = Map<String, dynamic>.from(event as Map);
      return IncomingPdfEvent(
        filePath: map['filePath'] as String,
        displayName: (map['displayName'] as String?) ?? 'Document.pdf',
        source: (map['source'] as String?) ?? 'external',
      );
    });
    return _incomingStream!;
  }

  /// Checks if the app was cold-launched with a PDF (via Share / Open With /
  /// Android Virtual Print Service) and consumes it once.
  Future<IncomingPdfEvent?> consumeInitialIncomingPdf() async {
    final result = await _method.invokeMapMethod<String, dynamic>(
      'consumeInitialIncomingPdf',
    );
    if (result == null || result['filePath'] == null) return null;
    return IncomingPdfEvent(
      filePath: result['filePath'] as String,
      displayName: (result['displayName'] as String?) ?? 'Document.pdf',
      source: (result['source'] as String?) ?? 'external',
    );
  }

  /// Inspects a local PDF file using the native vector PDF engine.
  Future<PdfDocumentInfo> inspectPdf(
    String filePath, {
    String? fallbackDisplayName,
  }) async {
    final result = await _method.invokeMapMethod<String, dynamic>(
      'inspectPdf',
      {'filePath': filePath},
    );
    if (result == null) {
      throw PlatformException(
        code: 'INSPECT_FAILED',
        message: 'Native PDF engine returned no metadata.',
      );
    }
    return PdfDocumentInfo(
      filePath: filePath,
      displayName: (result['displayName'] as String?) ??
          fallbackDisplayName ??
          filePath.split(RegExp(r'[/\\]')).last,
      pageCount: (result['pageCount'] as num).toInt(),
      fileSizeBytes: (result['fileSizeBytes'] as num?)?.toInt() ?? 0,
      isEncrypted: (result['isEncrypted'] as bool?) ?? false,
    );
  }

  /// Renders a lightweight PNG thumbnail for 0-based [pageIndex].
  Future<Uint8List?> renderPageThumbnail(
    String filePath,
    int pageIndex, {
    int maxWidth = 360,
  }) async {
    final bytes = await _method.invokeMethod<Uint8List>(
      'renderThumbnail',
      {
        'filePath': filePath,
        'pageIndex': pageIndex,
        'maxWidth': maxWidth,
      },
    );
    return bytes;
  }

  /// Losslessly builds a new PDF file at [outputPath] containing the exact
  /// [pages] sequence (including blank padding pages and 180-degree rotations)
  /// without rasterizing vector text.
  Future<String> buildPassPdf({
    required String sourcePath,
    required String outputPath,
    required List<PlannedPage> pages,
  }) async {
    final result = await _method.invokeMethod<String>(
      'buildPassPdf',
      {
        'sourcePath': sourcePath,
        'outputPath': outputPath,
        'pages': pages.map((p) => p.toNativeMap()).toList(),
      },
    );
    if (result == null) {
      throw PlatformException(
        code: 'BUILD_FAILED',
        message: 'Failed to generate pass PDF.',
      );
    }
    return result;
  }

  /// Hands [pdfPath] directly to the OS Print Manager (Android `PrintManager`
  /// or iOS AirPrint `UIPrintInteractionController`), allowing the user to pick
  /// any installed printer driver or Wi-Fi/USB printer.
  Future<bool> printPdf({
    required String pdfPath,
    required String jobName,
  }) async {
    final launched = await _method.invokeMethod<bool>(
      'printPdf',
      {
        'pdfPath': pdfPath,
        'jobName': jobName,
      },
    );
    return launched ?? false;
  }

  /// Opens Android's system Print Settings screen so the user can enable
  /// FlipPrint's Virtual Print Service in 1 tap (no-op on iOS).
  Future<void> openSystemPrintSettings() async {
    try {
      await _method.invokeMethod<void>('openPrintSettings');
    } catch (_) {
      // Unsupported on iOS or non-standard ROMs.
    }
  }
}
