import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/engine/calibration_recognizer.dart';

enum CalibrationScannerMode {
  /// Step 3 of Calibration Wizard: identifies X/Y and UP/DOWN on the back of Sheet "1".
  calibrateBack,

  /// Step 4 Verification Check: confirms the saved profile prints Back upright!
  verifyBack,
}

/// Live camera viewfinder powered by FlipPrint's pure-Dart [CalibrationRecognizer]
/// to read dual QR alignment markers (`FP:*:T` & `FP:*:B`) in real time.
class CalibrationScannerScreen extends StatefulWidget {
  const CalibrationScannerScreen({
    super.key,
    required this.mode,
  });

  final CalibrationScannerMode mode;

  @override
  State<CalibrationScannerScreen> createState() =>
      _CalibrationScannerScreenState();
}

class _CalibrationScannerScreenState extends State<CalibrationScannerScreen> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    formats: const [BarcodeFormat.qrCode],
  );

  bool _torchOn = false;
  bool _lockedResult = false;
  String _statusMessage = '';
  Color _statusTint = const Color(0xFF163E64);
  IconData _statusIcon = Icons.qr_code_scanner_rounded;

  CalibrationScanAnalysis? _detectedCalibration;
  VerificationScanAnalysis? _detectedVerification;

  @override
  void initState() {
    super.initState();
    _statusMessage = widget.mode == CalibrationScannerMode.calibrateBack
        ? 'Point camera at the BACK of Sheet "1" so both QR codes fit inside the frame.'
        : 'Point camera at the BACK of your Verification Sheet so both QR codes fit in frame.';
  }

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_lockedResult) return;

    final markers = <DetectedMarker>[];
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.isEmpty) continue;
      final corners = barcode.corners;
      final centerY = corners.isEmpty
          ? 0.0
          : corners.map((c) => c.dy).reduce((a, b) => a + b) / corners.length;
      markers.add(DetectedMarker(rawValue: raw, centerY: centerY));
    }
    if (markers.isEmpty) return;

    if (widget.mode == CalibrationScannerMode.calibrateBack) {
      final analysis = CalibrationRecognizer.analyzeCalibrationScan(markers);
      if (analysis.status == CalibrationScanStatus.detected) {
        HapticFeedback.mediumImpact();
        setState(() {
          _lockedResult = true;
          _detectedCalibration = analysis;
          _statusMessage = analysis.detectedSummary;
          _statusTint = const Color(0xFF0D9488);
          _statusIcon = Icons.check_circle_rounded;
        });
      } else if (analysis.status == CalibrationScanStatus.sameSideError) {
        HapticFeedback.heavyImpact();
        setState(() {
          _lockedResult = true;
          _detectedCalibration = analysis;
          _statusMessage = analysis.hint;
          _statusTint = const Color(0xFFB91C1C);
          _statusIcon = Icons.warning_amber_rounded;
        });
      } else {
        setState(() {
          _statusMessage = analysis.hint;
          _statusTint = analysis.status == CalibrationScanStatus.wrongSideFront
              ? const Color(0xFFB45309)
              : const Color(0xFF163E64);
          _statusIcon = analysis.status == CalibrationScanStatus.wrongSideFront
              ? Icons.flip_rounded
              : Icons.qr_code_scanner_rounded;
        });
      }
    } else {
      final analysis = CalibrationRecognizer.analyzeVerificationScan(markers);
      if (analysis.status == VerificationScanStatus.verifiedPerfect) {
        HapticFeedback.mediumImpact();
        setState(() {
          _lockedResult = true;
          _detectedVerification = analysis;
          _statusMessage = analysis.hint;
          _statusTint = const Color(0xFF0D9488);
          _statusIcon = Icons.verified_rounded;
        });
      } else if (analysis.status == VerificationScanStatus.backUpsideDown ||
          analysis.status == VerificationScanStatus.sameSideError) {
        HapticFeedback.heavyImpact();
        setState(() {
          _lockedResult = true;
          _detectedVerification = analysis;
          _statusMessage = analysis.hint;
          _statusTint = const Color(0xFFB45309);
          _statusIcon = Icons.warning_amber_rounded;
        });
      } else {
        setState(() {
          _statusMessage = analysis.hint;
          _statusTint = analysis.status == VerificationScanStatus.wrongSideFront
              ? const Color(0xFFB45309)
              : const Color(0xFF163E64);
          _statusIcon = analysis.status == VerificationScanStatus.wrongSideFront
              ? Icons.flip_rounded
              : Icons.qr_code_scanner_rounded;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCalibrate = widget.mode == CalibrationScannerMode.calibrateBack;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          isCalibrate ? 'Scan Back of Sheet "1"' : 'Verify Calibration Sheet',
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            tooltip: 'Toggle Flash',
            onPressed: () async {
              await _scannerController.toggleTorch();
              if (mounted) setState(() => _torchOn = !_torchOn);
            },
            icon: Icon(
              _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
              color: Colors.white,
            ),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _scannerController,
            onDetect: _onDetect,
          ),

          // Portrait page framing guide
          IgnorePointer(
            child: CustomPaint(
              painter: _PageFrameOverlayPainter(
                accent: _lockedResult ? _statusTint : Colors.white,
              ),
            ),
          ),

          // Top instruction reminder pill
          Positioned(
            top: 14,
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'Hold phone upright above the whole sheet so BOTH top & bottom QR codes are inside the box.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),

          // Bottom live recognition card
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _statusTint,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black45,
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(_statusIcon, color: Colors.white, size: 26),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _statusMessage,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_lockedResult) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white70),
                                minimumSize: const Size.fromHeight(46),
                              ),
                              onPressed: () {
                                setState(() {
                                  _lockedResult = false;
                                  _detectedCalibration = null;
                                  _detectedVerification = null;
                                  _statusTint = const Color(0xFF163E64);
                                  _statusIcon = Icons.qr_code_scanner_rounded;
                                  _statusMessage = 'Ready — point at the sheet again.';
                                });
                              },
                              child: const Text('Scan Again'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: _statusTint,
                                minimumSize: const Size.fromHeight(46),
                              ),
                              onPressed: () {
                                Navigator.of(context).pop(
                                  isCalibrate
                                      ? _detectedCalibration
                                      : _detectedVerification,
                                );
                              },
                              child: const Text('Use This Result'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageFrameOverlayPainter extends CustomPainter {
  _PageFrameOverlayPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final frameW = (size.width * 0.78).clamp(220.0, 340.0);
    final frameH = (frameW * 1.32).clamp(260.0, size.height * 0.56);
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.44),
      width: frameW,
      height: frameH,
    );

    // Dim outer region
    final outer = Path()..addRect(Offset.zero & size);
    final inner = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(18)));
    final cutout = Path.combine(PathOperation.difference, outer, inner);
    canvas.drawPath(
      cutout,
      Paint()..color = Colors.black.withValues(alpha: 0.48),
    );

    // Crisp border
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(18)),
      Paint()
        ..color = accent.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
  }

  @override
  bool shouldRepaint(covariant _PageFrameOverlayPainter oldDelegate) =>
      oldDelegate.accent != accent;
}
