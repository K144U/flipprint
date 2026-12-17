import 'dart:io';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Cross-platform pure-Dart image-to-PDF converter used when picking photos
/// inside FlipPrint (e.g. WhatsApp note photos or Gallery snapshots) on both
/// Android and iOS.
class ImageToPdfConverter {
  const ImageToPdfConverter._();

  static Future<String> convertImagesToPdf({
    required List<String> imagePaths,
    required String outputPath,
  }) async {
    if (imagePaths.isEmpty) {
      throw ArgumentError('At least one image path is required.');
    }

    final doc = pw.Document(
      title: 'FlipPrint Photos',
      author: 'FlipPrint',
    );

    var added = 0;
    for (final path in imagePaths) {
      final file = File(path);
      if (!await file.exists()) continue;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) continue;

      final image = pw.MemoryImage(bytes);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(20),
          build: (_) => pw.Center(
            child: pw.Image(image, fit: pw.BoxFit.contain),
          ),
        ),
      );
      added++;
    }

    if (added == 0) {
      throw StateError('No readable images could be added to the PDF.');
    }

    final outFile = File(outputPath);
    await outFile.parent.create(recursive: true);
    await outFile.writeAsBytes(await doc.save(), flush: true);
    return outFile.path;
  }
}
