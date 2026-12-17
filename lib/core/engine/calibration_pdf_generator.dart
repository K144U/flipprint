import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Generates ultra-clear, ink-saving vector PDFs for the Calibration Wizard
/// and the 1-Sheet Verification Test.
///
/// Every sheet includes BOTH large human-readable markings (giant letter/number,
/// bold TOP EDGE banner, spine indicator) AND dual machine-readable QR fiducials
/// (`FP:<CODE>:T` near top, `FP:<CODE>:B` near bottom) so FlipPrint's built-in
/// camera recognizer can automatically determine page order, 0°/180° rotation,
/// and even catch same-side printing mistakes in real time.
class CalibrationPdfGenerator {
  const CalibrationPdfGenerator._();

  static Future<Uint8List> buildPass1Pdf() async {
    final doc = pw.Document(
      title: 'FlipPrint Calibration Pass 1 (Front)',
      author: 'FlipPrint',
    );
    doc.addPage(
      _buildMarkedPage(
        bigGlyph: '1',
        sideBadge: 'PASS 1 | FRONT - SHEET 1',
        topQrCode: 'FP:1:T',
        bottomQrCode: 'FP:1:B',
        footerNote:
            'Keep Sheet 1 and Sheet 2 together in order, flip stack over, and print Pass 2.',
        showSpineHint: true,
      ),
    );
    doc.addPage(
      _buildMarkedPage(
        bigGlyph: '3',
        sideBadge: 'PASS 1 | FRONT - SHEET 2',
        topQrCode: 'FP:3:T',
        bottomQrCode: 'FP:3:B',
        footerNote:
            'Keep Sheet 1 and Sheet 2 together in order, flip stack over, and print Pass 2.',
        showSpineHint: true,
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
      _buildMarkedPage(
        bigGlyph: 'X',
        sideBadge: 'PASS 2 | BACK - 1ST PRINTED',
        topQrCode: 'FP:X:T',
        bottomQrCode: 'FP:X:B',
        footerNote:
            'Hold Sheet 1 upright, flip left-to-right like a book, and scan or check this side.',
      ),
    );
    doc.addPage(
      _buildMarkedPage(
        bigGlyph: 'Y',
        sideBadge: 'PASS 2 | BACK - 2ND PRINTED',
        topQrCode: 'FP:Y:T',
        bottomQrCode: 'FP:Y:B',
        footerNote:
            'Hold Sheet 1 upright, flip left-to-right like a book, and scan or check this side.',
      ),
    );
    return doc.save();
  }

  /// 1-sheet verification Pass 1 (Front) used to double-check a saved profile.
  static Future<Uint8List> buildVerificationFrontPdf() async {
    final doc = pw.Document(
      title: 'FlipPrint Verification Front',
      author: 'FlipPrint',
    );
    doc.addPage(
      _buildMarkedPage(
        bigGlyph: 'OK',
        sideBadge: 'VERIFY | FRONT (PAGE 1)',
        topQrCode: 'FP:VF:T',
        bottomQrCode: 'FP:VF:B',
        footerNote:
            'Flip this single sheet using your calibrated motion and print Verification Back.',
        showSpineHint: true,
      ),
    );
    return doc.save();
  }

  /// 1-sheet verification Pass 2 (Back), pre-rotated 180° when the calibrated
  /// profile requires back-side rotation for long-edge (book) printing.
  static Future<Uint8List> buildVerificationBackPdf({
    required bool rotate180,
  }) async {
    final doc = pw.Document(
      title: 'FlipPrint Verification Back',
      author: 'FlipPrint',
    );
    doc.addPage(
      _buildMarkedPage(
        bigGlyph: '2',
        sideBadge: 'VERIFY | BACK (PAGE 2)',
        topQrCode: 'FP:VB:T',
        bottomQrCode: 'FP:VB:B',
        footerNote:
            'Flip the sheet left-to-right like a book. This side should read upright!',
        rotatePage180: rotate180,
      ),
    );
    return doc.save();
  }

  static pw.Page _buildMarkedPage({
    required String bigGlyph,
    required String sideBadge,
    required String topQrCode,
    required String bottomQrCode,
    required String footerNote,
    bool showSpineHint = false,
    bool rotatePage180 = false,
  }) {
    return pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (context) {
        final content = pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey800, width: 2),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
          ),
          padding: const pw.EdgeInsets.all(22),
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              // TOP ZONE: Bold TOP EDGE arrow + TOP QR fiducial
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 14,
                      ),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey200,
                        border: pw.Border.all(color: PdfColors.black, width: 1.5),
                        borderRadius:
                            const pw.BorderRadius.all(pw.Radius.circular(10)),
                      ),
                      child: pw.Row(
                        children: [
                          pw.CustomPaint(
                            size: const PdfPoint(44, 42),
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
                          pw.SizedBox(width: 14),
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                'TOP EDGE',
                                style: pw.TextStyle(
                                  fontSize: 22,
                                  fontWeight: pw.FontWeight.bold,
                                  letterSpacing: 2,
                                ),
                              ),
                              pw.Text(
                                'Arrow must point UP when upright',
                                style: const pw.TextStyle(
                                  fontSize: 10,
                                  color: PdfColors.grey800,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 14),
                  _buildQrBox(topQrCode, 'TOP'),
                ],
              ),

              // CENTER ZONE: Giant human-readable identifier + optional spine marker
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.center,
                children: [
                  if (showSpineHint) ...[
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        vertical: 42,
                        horizontal: 8,
                      ),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(
                          color: PdfColors.grey600,
                          style: pw.BorderStyle.dashed,
                          width: 1.5,
                        ),
                        borderRadius:
                            const pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.Text(
                        'BOOK\nSPINE\nEDGE',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 24),
                  ],
                  pw.Expanded(
                    child: pw.Column(
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 7,
                          ),
                          decoration: pw.BoxDecoration(
                            border:
                                pw.Border.all(color: PdfColors.black, width: 1.5),
                            borderRadius:
                                const pw.BorderRadius.all(pw.Radius.circular(20)),
                          ),
                          child: pw.Text(
                            sideBadge,
                            style: pw.TextStyle(
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 14),
                        pw.Text(
                          bigGlyph,
                          style: pw.TextStyle(
                            fontSize: bigGlyph.length > 1 ? 130 : 175,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // BOTTOM ZONE: Footer instructions + BOTTOM QR fiducial
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'FlipPrint Auto-Calibration Sheet',
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          footerNote,
                          style: const pw.TextStyle(
                            fontSize: 10,
                            color: PdfColors.grey800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 14),
                  _buildQrBox(bottomQrCode, 'BOTTOM'),
                ],
              ),
            ],
          ),
        );

        if (!rotatePage180) return content;

        return pw.Transform.rotateBox(
          angle: math.pi,
          child: content,
        );
      },
    );
  }

  static pw.Widget _buildQrBox(String data, String label) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: PdfColors.black, width: 1.2),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Column(
        children: [
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(
              errorCorrectLevel: pw.BarcodeQRCorrectionLevel.high,
            ),
            data: data,
            width: 82,
            height: 82,
            drawText: false,
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 7.5,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}
