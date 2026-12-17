import 'package:flipprint/core/engine/calibration_pdf_generator.dart';
import 'package:flipprint/core/engine/calibration_recognizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CalibrationRecognizer (Step 3 Auto-Detection)', () {
    test('detects Letter X upright when FP:X:T is above FP:X:B', () {
      final result = CalibrationRecognizer.analyzeCalibrationScan(const [
        DetectedMarker(rawValue: 'FP:X:T', centerY: 120),
        DetectedMarker(rawValue: 'FP:X:B', centerY: 540),
      ]);

      expect(result.status, equals(CalibrationScanStatus.detected));
      expect(result.letterIsY, isFalse);
      expect(result.arrowPointsDown, isFalse);
    });

    test('detects Letter Y upside-down when FP:Y:T is below FP:Y:B', () {
      final result = CalibrationRecognizer.analyzeCalibrationScan(const [
        DetectedMarker(rawValue: 'FP:Y:B', centerY: 110),
        DetectedMarker(rawValue: 'FP:Y:T', centerY: 580),
      ]);

      expect(result.status, equals(CalibrationScanStatus.detected));
      expect(result.letterIsY, isTrue);
      expect(result.arrowPointsDown, isTrue);
    });

    test('auto-detects same-side printing mistake when Front and Back coexist',
        () {
      final result = CalibrationRecognizer.analyzeCalibrationScan(const [
        DetectedMarker(rawValue: 'FP:1:T', centerY: 100),
        DetectedMarker(rawValue: 'FP:X:T', centerY: 105),
      ]);

      expect(result.status, equals(CalibrationScanStatus.sameSideError));
    });

    test('warns gently when user scans Front side instead of flipping to Back',
        () {
      final result = CalibrationRecognizer.analyzeCalibrationScan(const [
        DetectedMarker(rawValue: 'FP:1:T', centerY: 100),
        DetectedMarker(rawValue: 'FP:1:B', centerY: 500),
      ]);

      expect(result.status, equals(CalibrationScanStatus.wrongSideFront));
    });

    test('asks to pull back when only one back QR marker is visible', () {
      final result = CalibrationRecognizer.analyzeCalibrationScan(const [
        DetectedMarker(rawValue: 'FP:Y:T', centerY: 200),
      ]);

      expect(result.status, equals(CalibrationScanStatus.needsMoreInfo));
    });
  });

  group('CalibrationRecognizer (1-Sheet Verification Check)', () {
    test('verifies perfect upright alignment on verification back', () {
      final result = CalibrationRecognizer.analyzeVerificationScan(const [
        DetectedMarker(rawValue: 'FP:VB:T', centerY: 90),
        DetectedMarker(rawValue: 'FP:VB:B', centerY: 480),
      ]);
      expect(result.status, equals(VerificationScanStatus.verifiedPerfect));
    });

    test('catches inverted back on verification sheet for 1-tap auto-fix', () {
      final result = CalibrationRecognizer.analyzeVerificationScan(const [
        DetectedMarker(rawValue: 'FP:VB:T', centerY: 480),
        DetectedMarker(rawValue: 'FP:VB:B', centerY: 90),
      ]);
      expect(result.status, equals(VerificationScanStatus.backUpsideDown));
    });

    test('generates valid verification PDFs both upright and 180-rotated',
        () async {
      final front = await CalibrationPdfGenerator.buildVerificationFrontPdf();
      final back0 = await CalibrationPdfGenerator.buildVerificationBackPdf(
        rotate180: false,
      );
      final back180 = await CalibrationPdfGenerator.buildVerificationBackPdf(
        rotate180: true,
      );

      expect(String.fromCharCodes(front.sublist(0, 5)), equals('%PDF-'));
      expect(String.fromCharCodes(back0.sublist(0, 5)), equals('%PDF-'));
      expect(String.fromCharCodes(back180.sublist(0, 5)), equals('%PDF-'));
    });
  });
}
