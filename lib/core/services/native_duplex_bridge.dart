import 'dart:async';

import 'package:flutter/services.dart';

import '../engine/duplex_planner.dart';
import '../engine/imposition_planner.dart';

/// Metadata returned by the native PDF engine (PDFBox-Android / iOS PDFKit).
class PdfDocumentInfo {
  const PdfDocumentInfo({
    required this.filePath,
    required this.displayName,
    required this.pageCount,
    required this.fileSizeBytes,
    this.isEncrypted = false,
    this.hasMixedOrientations = false,
  });

  final String filePath;
  final String displayName;
  final int pageCount;
  final int fileSizeBytes;
  final bool isEncrypted;
  final bool hasMixedOrientations;
}

/// Incoming PDF delivered from Android Share / Open-With / Virtual PrintService
/// / Shared Photos, or iOS Share / Open-In.
class IncomingPdfEvent {
  const IncomingPdfEvent({
    required this.filePath,
    required this.displayName,
    required this.source,
  });

  final String filePath;
  final String displayName;
  final String source;
}

class NativeDuplexBridge {
  NativeDuplexBridge._();

  static final NativeDuplexBridge instance = NativeDuplexBridge._();

  static const MethodChannel _method =
      MethodChannel('org.flipprint.flipprint/duplex');
  static const EventChannel _incomingChannel =
      EventChannel('org.flipprint.flipprint/incoming_pdf');

  Stream<IncomingPdfEvent>? _incomingStream;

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
      hasMixedOrientations: (result['hasMixedOrientations'] as bool?) ?? false,
    );
  }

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

  /// Losslessly builds a Normal 1-Up, 2-Up, or Saddle-Stitch Booklet pass PDF
  /// with optional automatic landscape alignment.
  Future<String> buildImposedPassPdf({
    required String sourcePath,
    required String outputPath,
    required List<ImposedSide> sides,
    bool autoAlignLandscape = false,
  }) async {
    final result = await _method.invokeMethod<String>(
      'buildImposedPassPdf',
      {
        'sourcePath': sourcePath,
        'outputPath': outputPath,
        'sides': sides.map((s) => s.toNativeMap()).toList(),
        'autoAlignLandscape': autoAlignLandscape,
      },
    );
    if (result == null) {
      throw PlatformException(
        code: 'BUILD_FAILED',
        message: 'Failed to generate imposed pass PDF.',
      );
    }
    return result;
  }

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

  Future<void> openSystemPrintSettings() async {
    try {
      await _method.invokeMethod<void>('openPrintSettings');
    } catch (_) {
      // Unsupported on iOS or non-standard ROMs.
    }
  }
}
