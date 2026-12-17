/// Represents a single QR calibration marker spotted by the phone's camera,
/// with its vertical position [centerY] (smaller Y = higher up in the frame).
class DetectedMarker {
  const DetectedMarker({
    required this.rawValue,
    required this.centerY,
  });

  final String rawValue;
  final double centerY;
}

enum CalibrationScanStatus {
  /// Still scanning — waiting to see both TOP and BOTTOM markers clearly.
  needsMoreInfo,

  /// Detected Sheet 1 / Sheet 3 front instead of the back side.
  wrongSideFront,

  /// Detected BOTH front and back markers printed onto the same side of paper!
  sameSideError,

  /// Successfully determined exact Pass 2 letter (X or Y) & orientation (UP or DOWN).
  detected,
}

class CalibrationScanAnalysis {
  const CalibrationScanAnalysis({
    required this.status,
    required this.hint,
    this.letterIsY,
    this.arrowPointsDown,
  });

  final CalibrationScanStatus status;
  final String hint;
  final bool? letterIsY;
  final bool? arrowPointsDown;

  String get detectedSummary {
    if (status != CalibrationScanStatus.detected) return hint;
    final letter = (letterIsY ?? false) ? 'Y' : 'X';
    final arrow = (arrowPointsDown ?? false) ? 'DOWN (upside-down)' : 'UP (upright)';
    return 'Detected Letter "$letter" with Arrow pointing $arrow';
  }
}

enum VerificationScanStatus {
  needsMoreInfo,
  wrongSideFront,
  sameSideError,
  verifiedPerfect,
  backUpsideDown,
}

class VerificationScanAnalysis {
  const VerificationScanAnalysis({
    required this.status,
    required this.hint,
  });

  final VerificationScanStatus status;
  final String hint;
}

/// Pure-Dart recognition engine that analyzes FlipPrint's dual-QR calibration
/// markers (`FP:<CODE>:T` and `FP:<CODE>:B`) to auto-calibrate and auto-verify
/// printer orientation without any manual guesswork.
class CalibrationRecognizer {
  const CalibrationRecognizer._();

  static const _frontCodes = {'1', '3'};
  static const _backCodes = {'X', 'Y'};

  static ({String code, String pos})? _parseMarker(String raw) {
    final parts = raw.trim().toUpperCase().split(':');
    if (parts.length != 3 || parts[0] != 'FP') return null;
    final code = parts[1];
    final pos = parts[2];
    if (pos != 'T' && pos != 'B') return null;
    return (code: code, pos: pos);
  }

  /// Analyzes markers seen while scanning the **back of Sheet "1"** during
  /// Step 3 of the Calibration Wizard.
  static CalibrationScanAnalysis analyzeCalibrationScan(
    List<DetectedMarker> markers,
  ) {
    final frontSeen = <String>{};
    final backTopY = <String, double>{};
    final backBotY = <String, double>{};

    for (final m in markers) {
      final parsed = _parseMarker(m.rawValue);
      if (parsed == null) continue;

      if (_frontCodes.contains(parsed.code)) {
        frontSeen.add(parsed.code);
      } else if (_backCodes.contains(parsed.code)) {
        if (parsed.pos == 'T') {
          backTopY[parsed.code] = m.centerY;
        } else {
          backBotY[parsed.code] = m.centerY;
        }
      }
    }

    final hasBack = backTopY.isNotEmpty || backBotY.isNotEmpty;
    if (frontSeen.isNotEmpty && hasBack) {
      return const CalibrationScanAnalysis(
        status: CalibrationScanStatus.sameSideError,
        hint:
            'Both Front and Back printed on the same side! Reload paper face-down instead of face-up (or vice versa) and retry.',
      );
    }

    if (frontSeen.isNotEmpty && !hasBack) {
      final numLabel = frontSeen.contains('1') ? '1' : '3';
      return CalibrationScanAnalysis(
        status: CalibrationScanStatus.wrongSideFront,
        hint:
            'That is the Front side (Sheet "$numLabel"). Flip Sheet "1" left-to-right like turning a book page to scan its Back.',
      );
    }

    // Check if we have BOTH TOP and BOTTOM markers for either X or Y!
    for (final code in const ['X', 'Y']) {
      final topY = backTopY[code];
      final botY = backBotY[code];
      if (topY != null && botY != null && (topY - botY).abs() > 1e-3) {
        final letterIsY = code == 'Y';
        // In camera/screen coordinates, smaller Y is HIGHER (top of image).
        // If TOP QR is below BOTTOM QR (topY > botY), the back printed upside-down!
        final arrowPointsDown = topY > botY;
        return CalibrationScanAnalysis(
          status: CalibrationScanStatus.detected,
          letterIsY: letterIsY,
          arrowPointsDown: arrowPointsDown,
          hint: 'Locked onto "$code" (${arrowPointsDown ? "Upside-Down" : "Upright"})!',
        );
      }
    }

    if (hasBack) {
      final seenCode =
          backTopY.keys.firstOrNull ?? backBotY.keys.firstOrNull ?? 'back';
      return CalibrationScanAnalysis(
        status: CalibrationScanStatus.needsMoreInfo,
        hint:
            'Spotted "$seenCode" — pull phone slightly back so BOTH the TOP and BOTTOM QR codes fit in view.',
      );
    }

    return const CalibrationScanAnalysis(
      status: CalibrationScanStatus.needsMoreInfo,
      hint:
          'Point camera at the back of Sheet "1" so both QR codes (top & bottom) are visible.',
    );
  }

  /// Analyzes markers seen while scanning the **back of the 1-Sheet Verification
  /// Test** after saving a calibrated profile.
  static VerificationScanAnalysis analyzeVerificationScan(
    List<DetectedMarker> markers,
  ) {
    var sawFront = false;
    double? backTopY;
    double? backBotY;

    for (final m in markers) {
      final parsed = _parseMarker(m.rawValue);
      if (parsed == null) continue;

      if (parsed.code == 'VF') {
        sawFront = true;
      } else if (parsed.code == 'VB') {
        if (parsed.pos == 'T') {
          backTopY = m.centerY;
        } else {
          backBotY = m.centerY;
        }
      }
    }

    final sawBack = backTopY != null || backBotY != null;
    if (sawFront && sawBack) {
      return const VerificationScanAnalysis(
        status: VerificationScanStatus.sameSideError,
        hint:
            'Front and Back printed on the same side! Remember to flip the sheet over before Pass 2.',
      );
    }

    if (sawFront && !sawBack) {
      return const VerificationScanAnalysis(
        status: VerificationScanStatus.wrongSideFront,
        hint:
            'That is the Front side! Flip the sheet left-to-right like a book page to scan its Back.',
      );
    }

    if (backTopY != null && backBotY != null && (backTopY - backBotY).abs() > 1e-3) {
      if (backTopY < backBotY) {
        return const VerificationScanAnalysis(
          status: VerificationScanStatus.verifiedPerfect,
          hint: 'Perfect alignment! Front and Back match upright like a book.',
        );
      } else {
        return const VerificationScanAnalysis(
          status: VerificationScanStatus.backUpsideDown,
          hint:
              'Back side printed upside-down. Tap "Auto-Fix Profile" to flip the 180° setting automatically!',
        );
      }
    }

    if (sawBack) {
      return const VerificationScanAnalysis(
        status: VerificationScanStatus.needsMoreInfo,
        hint: 'Almost there — fit BOTH top and bottom QR codes in the frame.',
      );
    }

    return const VerificationScanAnalysis(
      status: VerificationScanStatus.needsMoreInfo,
      hint: 'Point camera at the back of your Verification Sheet.',
    );
  }
}
