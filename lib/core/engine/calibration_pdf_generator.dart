import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Generates ultra-crisp, ink-saving vector PDFs for the 2-sheet Printer
/// Calibration Wizard.
///
/// Pass 1 prints 2 front sheets:
/// - Sheet 1: giant "1", upward arrow "▲ TOP", "FRONT — SHEET 1"
/// - Sheet 2: giant "3", upward arrow "▲ TOP", "FRONT — SHEET 2"
///
/// Pass 2 prints 2 back sheets:
/// - First back page: giant "X", upward arrow "▲ TOP", "BACK — FIRST"
/// - Second back page: giant "Y", upward arrow "▲ TOP", "BACK — SECOND"
class CalibrationPdfGenerator {
  const CalibrationPdfGenerator._();

  static Future<Uint8List> buildPass1Pdf() async {
    final doc = pw.Document(
      title: 'FlipPrint Calibration Pass 1 (Front)',
      author: 'FlipPrint',
    );
    doc.addPage(
      _buildCalibrationPage(
        bigGlyph: '1',
        sideBadge: 'PASS 1 | FRONT (SHEET 1)',
        footerNote:
            'Keep both sheets in order, flip stack over, and print Calibration Pass 2.',
      ),
    );
    doc.addPage(
      _buildCalibrationPage(
        bigGlyph: '3',
        sideBadge: 'PASS 1 | FRONT (SHEET 2)',
        footerNote:
            'Keep both sheets in order, flip stack over, and print Calibration Pass 2.',
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> buildPass2Pdf() async {
    final doc = pw.Document(
      title: 'FlipPrint Calibration Pass 2 (Back)',
      author: 'FlipPrint',
    );
    doc.addPage(
      _buildCalibrationPage(
        bigGlyph: 'X',
        sideBadge: 'PASS 2 | BACK (1ST PRINTED)',
        footerNote:
            'Look at the sheet with "1" on the front, flip left-to-right like a book, and check this letter & arrow.',
      ),
    );
    doc.addPage(
      _buildCalibrationPage(
        bigGlyph: 'Y',
        sideBadge: 'PASS 2 | BACK (2ND PRINTED)',
        footerNote:
            'Look at the sheet with "1" on the front, flip left-to-right like a book, and check this letter & arrow.',
      ),
    );
    return doc.save();
  }

  static pw.Page _buildCalibrationPage({
    required String bigGlyph,
    required String sideBadge,
    required String footerNote,
  }) {
    return pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) {
        return pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey700, width: 2),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
          ),
          padding: const pw.EdgeInsets.all(28),
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              // Big unmistakable TOP arrow
              pw.Column(
                children: [
                  pw.CustomPaint(
                    size: const PdfPoint(90, 64),
                    painter: (canvas, size) {
                      canvas
                        ..setFillColor(PdfColors.black)
                        ..moveTo(size.x / 2, size.y)
                        ..lineTo(size.x, size.y * 0.42)
                        ..lineTo(size.x * 0.68, size.y * 0.42)
                        ..lineTo(size.x * 0.68, 0)
                        ..lineTo(size.x * 0.32, 0)
                        ..lineTo(size.x * 0.32, size.y * 0.42)
                        ..lineTo(0, size.y * 0.42)
                        ..closePath()
                        ..fillPath();
                    },
                  ),
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'TOP EDGE',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 3,
                    ),
                  ),
                ],
              ),

              // Huge center identifier
              pw.Column(
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.black, width: 1.5),
                      borderRadius:
                          const pw.BorderRadius.all(pw.Radius.circular(20)),
                    ),
                    child: pw.Text(
                      sideBadge,
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  pw.SizedBox(height: 16),
                  pw.Text(
                    bigGlyph,
                    style: pw.TextStyle(
                      fontSize: 190,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),

              // Footer
              pw.Column(
                children: [
                  pw.Divider(color: PdfColors.grey500),
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'FlipPrint Calibration Sheet',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    footerNote,
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(
                      fontSize: 11,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
