import 'package:material_ui/material_ui.dart';

import '../../core/engine/calibration_recognizer.dart';
import '../../core/models/printer_profile.dart';
import '../../state/app_controller.dart';
import '../widgets/animated_paper_flip.dart';
import 'calibration_scanner_screen.dart';

/// Detailed, beginner-friendly 5-step Printer Calibration Wizard featuring:
/// 1. Clear tray & paper preparation
/// 2. Pass 1 front test sheets (1 & 3 with QR fiducials)
/// 3. Animated 3D flip guidance & Pass 2 back sheets (X & Y with QR fiducials)
/// 4. Built-in Live Camera Auto-Recognition (with manual fallback cards)
/// 5. Optional 1-Sheet Verification Test with 1-tap Auto-Fix!
class CalibrationWizardScreen extends StatefulWidget {
  const CalibrationWizardScreen({
    super.key,
    required this.controller,
  });

  final FlipPrintController controller;

  @override
  State<CalibrationWizardScreen> createState() =>
      _CalibrationWizardScreenState();
}

class _CalibrationWizardScreenState extends State<CalibrationWizardScreen> {
  final _nameController = TextEditingController(text: 'My Printer');

  int _step = 0; // 0: Intro, 1: Pass 1, 2: Flip & Pass 2, 3: Scan/Check, 4: Verify
  bool _pass1Printed = false;
  bool _pass2Printed = false;

  bool? _letterIsY;
  bool? _arrowPointsDown;
  bool _detectedByCamera = false;
  bool _showSameSideTip = false;

  PrinterProfile? _savedProfile;
  VerificationScanAnalysis? _verificationResult;
  bool _verifyFrontPrinted = false;
  bool _verifyBackPrinted = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _scanBackSheetWithCamera() async {
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute(
        builder: (_) => const CalibrationScannerScreen(
          mode: CalibrationScannerMode.calibrateBack,
        ),
      ),
    );
    if (!mounted || result is! CalibrationScanAnalysis) return;

    if (result.status == CalibrationScanStatus.detected) {
      setState(() {
        _letterIsY = result.letterIsY;
        _arrowPointsDown = result.arrowPointsDown;
        _detectedByCamera = true;
        _showSameSideTip = false;
      });
    } else if (result.status == CalibrationScanStatus.sameSideError) {
      setState(() {
        _showSameSideTip = true;
      });
    }
  }

  Future<void> _saveCalibrationAndContinue() async {
    if (_letterIsY == null || _arrowPointsDown == null) return;
    final profile = PrinterProfile.fromCalibration(
      id: 'cal_${DateTime.now().millisecondsSinceEpoch}',
      name: _nameController.text,
      letterOnBackOfSheet1IsY: _letterIsY!,
      arrowOnBackPointsDown: _arrowPointsDown!,
    );
    await widget.controller.saveCustomProfile(profile);
    if (!mounted) return;
    setState(() {
      _savedProfile = profile;
      _step = 4;
    });
  }

  Future<void> _scanVerificationSheet() async {
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute(
        builder: (_) => const CalibrationScannerScreen(
          mode: CalibrationScannerMode.verifyBack,
        ),
      ),
    );
    if (!mounted || result is! VerificationScanAnalysis) return;
    setState(() {
      _verificationResult = result;
    });
  }

  Future<void> _autoFixSavedProfile() async {
    final p = _savedProfile;
    if (p == null) return;
    final fixed = await widget.controller.autoFixProfileRotation(p);
    if (!mounted) return;
    setState(() {
      _savedProfile = fixed;
      _verificationResult = const VerificationScanAnalysis(
        status: VerificationScanStatus.verifiedPerfect,
        hint: 'Auto-Fixed! FlipPrint flipped the 180° rotation setting for your printer.',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final busy = widget.controller.isBusy;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              _step == 4 ? 'Calibration Saved' : 'Calibrate Printer',
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                // 5-segment progress indicator
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                  child: Row(
                    children: List.generate(5, (i) {
                      final active = i <= _step;
                      return Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          height: 6,
                          margin: EdgeInsets.only(right: i < 4 ? 6 : 0),
                          decoration: BoxDecoration(
                            color: active
                                ? (i == 4 ? scheme.secondary : scheme.primary)
                                : scheme.outlineVariant.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      );
                    }),
                  ),
                ),

                if (widget.controller.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Card(
                      color: scheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline_rounded,
                                color: scheme.onErrorContainer),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.controller.errorMessage!,
                                style:
                                    TextStyle(color: scheme.onErrorContainer),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                    child: switch (_step) {
                      0 => _buildStep0Intro(scheme),
                      1 => _buildStep1Pass1(scheme),
                      2 => _buildStep2Pass2(scheme),
                      3 => _buildStep3Recognize(scheme),
                      _ => _buildStep4Verify(scheme, busy),
                    },
                  ),
                ),

                _buildBottomBar(scheme, busy),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStep0Intro(ColorScheme scheme) {
    return Column(
      children: [
        const AnimatedPaperFlip(
          frontLabel: '1',
          backLabel: 'X',
          compact: true,
        ),
        const SizedBox(height: 16),
        Text(
          '2-Sheet Perfect Alignment',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Do this once per printer. FlipPrint prints 2 lightweight sheets with QR markers, then uses your phone camera to auto-detect your exact printer tray physics.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Printer Name',
                    hintText: 'e.g., Home HP DeskJet, Office Brother',
                    prefixIcon: Icon(Icons.print_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'What you need (takes ~45 seconds):',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                const _GuideItem(
                  number: '1',
                  text: 'Load 2 blank sheets (scrap paper is totally fine).',
                ),
                const SizedBox(height: 6),
                const _GuideItem(
                  number: '2',
                  text: 'Keep your printer connected via Wi-Fi / USB.',
                ),
                const SizedBox(height: 6),
                const _GuideItem(
                  number: '3',
                  text: 'FlipPrint will scan the result with your camera (or let you pick visually).',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep1Pass1(ColorScheme scheme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _MiniCalSheet(glyph: '1', badge: 'SHEET 1', accent: scheme.primary),
                const SizedBox(width: 14),
                _MiniCalSheet(glyph: '3', badge: 'SHEET 2', accent: scheme.primary),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Step 1 — Print Front Test Sheets',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 12),
            const _GuideItem(
              number: '1',
              text: 'Tap "Print Front Sheets (1 & 3)" below.',
            ),
            const SizedBox(height: 8),
            const _GuideItem(
              number: '2',
              text: 'In the print dialog, choose your real physical printer (not FlipPrint) and leave Copies at 1.',
            ),
            const SizedBox(height: 8),
            const _GuideItem(
              number: '3',
              text: 'Wait for BOTH sheets ("1" and "3") to finish coming out, then tap Next.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep2Pass2(ColorScheme scheme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const AnimatedPaperFlip(frontLabel: '1', backLabel: 'X'),
            const SizedBox(height: 16),
            Text(
              'Step 2 — Flip & Reload Exactly Like This',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 12),
            const _GuideItem(
              number: '1',
              text: 'Pick up BOTH printed sheets together straight from the output tray — do NOT swap or shuffle their order.',
            ),
            const SizedBox(height: 8),
            const _GuideItem(
              number: '2',
              text: 'Flip the 2-sheet stack over left-to-right (like turning a book page) so the blank side will receive ink/toner.',
            ),
            const SizedBox(height: 8),
            const _GuideItem(
              number: '3',
              text: 'Place the stack neatly back into the paper tray and remember this exact flip motion — you will always use it!',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline_rounded,
                      size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Tip: On most home inkjets, put the printed side facing DOWN in the input tray. On front-loading lasers, printed side usually faces UP.',
                      style: TextStyle(fontSize: 12, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep3Recognize(ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Hero instruction + Camera Auto-Scan button
        Card(
          color: scheme.secondaryContainer.withValues(alpha: 0.45),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.qr_code_scanner_rounded,
                        color: scheme.secondary, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Auto-Detect with Camera',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Pick up the sheet with "1" on the front, hold "1" upright, flip it left-to-right like turning a book page, and scan its back:',
                  style: TextStyle(fontSize: 13.5, height: 1.35),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.secondary,
                    foregroundColor: scheme.onSecondary,
                  ),
                  onPressed: _scanBackSheetWithCamera,
                  icon: const Icon(Icons.camera_alt_rounded),
                  label: Text(
                    _detectedByCamera
                        ? 'Rescan Back of Sheet "1"'
                        : 'Scan Back of Sheet "1"',
                  ),
                ),
                if (_detectedByCamera &&
                    _letterIsY != null &&
                    _arrowPointsDown != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_rounded,
                            color: scheme.secondary, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Camera detected Letter "${_letterIsY! ? "Y" : "X"}" with Arrow pointing ${_arrowPointsDown! ? "DOWN (180°)" : "UP (upright)"}!',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        if (_showSameSideTip) ...[
          const SizedBox(height: 12),
          Card(
            color: scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded,
                      color: scheme.onErrorContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Both Front and Back printed on the same side! Tap "Back to Pass 2", load 2 fresh scrap sheets, and insert them face-down instead of face-up (or vice versa).',
                      style: TextStyle(
                        color: scheme.onErrorContainer,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 18),
        Text(
          'Or select manually (matches back of Sheet "1"):',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _VisualSheetChoice(
                glyph: 'X',
                arrowUp: true,
                caption: 'Letter X',
                selected: _letterIsY == false,
                onTap: () => setState(() {
                  _letterIsY = false;
                  _detectedByCamera = false;
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _VisualSheetChoice(
                glyph: 'Y',
                arrowUp: true,
                caption: 'Letter Y',
                selected: _letterIsY == true,
                onTap: () => setState(() {
                  _letterIsY = true;
                  _detectedByCamera = false;
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _VisualSheetChoice(
                glyph: _letterIsY == true ? 'Y' : 'X',
                arrowUp: true,
                caption: 'Arrow UP (upright)',
                selected: _arrowPointsDown == false,
                onTap: () => setState(() {
                  _arrowPointsDown = false;
                  _detectedByCamera = false;
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _VisualSheetChoice(
                glyph: _letterIsY == true ? 'Y' : 'X',
                arrowUp: false,
                caption: 'Arrow DOWN (flipped)',
                selected: _arrowPointsDown == true,
                onTap: () => setState(() {
                  _arrowPointsDown = true;
                  _detectedByCamera = false;
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton.icon(
            onPressed: () =>
                setState(() => _showSameSideTip = !_showSameSideTip),
            icon: const Icon(Icons.help_outline_rounded, size: 18),
            label: const Text('Both printed on the same side?'),
          ),
        ),
      ],
    );
  }

  Widget _buildStep4Verify(ColorScheme scheme, bool busy) {
    final profile = _savedProfile;
    if (profile == null) return const SizedBox.shrink();
    final ver = _verificationResult;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          color: scheme.primaryContainer.withValues(alpha: 0.35),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.verified_rounded,
                        color: scheme.secondary, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '"${profile.name}" Saved!',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Learned settings: ${profile.description} • Automatic odd-page blank padding enabled.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Built-in 1-Sheet Verification Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.fact_check_outlined, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Optional: 1-Sheet Confidence Check',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Want 100% proof before printing a real PDF? Print 1 verification sheet using your new profile and let FlipPrint\'s camera confirm it!',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy
                            ? null
                            : () async {
                                await widget.controller
                                    .printVerificationFront();
                                if (mounted) {
                                  setState(() => _verifyFrontPrinted = true);
                                }
                              },
                        child: Text(
                          _verifyFrontPrinted ? '1. Front ✓' : '1. Print Front',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy
                            ? null
                            : () async {
                                await widget.controller
                                    .printVerificationBack(profile);
                                if (mounted) {
                                  setState(() => _verifyBackPrinted = true);
                                }
                              },
                        child: Text(
                          _verifyBackPrinted ? '2. Back ✓' : '2. Flip & Back',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  onPressed: _scanVerificationSheet,
                  icon: const Icon(Icons.camera_alt_rounded),
                  label: const Text('3. Scan Back with Camera to Verify'),
                ),

                if (ver != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: ver.status == VerificationScanStatus.verifiedPerfect
                          ? scheme.secondaryContainer
                          : scheme.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              ver.status ==
                                      VerificationScanStatus.verifiedPerfect
                                  ? Icons.check_circle_rounded
                                  : Icons.warning_amber_rounded,
                              color: ver.status ==
                                      VerificationScanStatus.verifiedPerfect
                                  ? scheme.onSecondaryContainer
                                  : scheme.onErrorContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                ver.hint,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: ver.status ==
                                          VerificationScanStatus.verifiedPerfect
                                      ? scheme.onSecondaryContainer
                                      : scheme.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (ver.status ==
                            VerificationScanStatus.backUpsideDown) ...[
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: _autoFixSavedProfile,
                            icon: const Icon(Icons.auto_fix_high_rounded),
                            label: const Text('Auto-Fix 180° Rotation Now'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomBar(ColorScheme scheme, bool busy) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: switch (_step) {
        0 => FilledButton.icon(
            onPressed: () => setState(() => _step = 1),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Start Calibration'),
          ),
        1 => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        await widget.controller.printCalibrationPass1();
                        if (mounted) setState(() => _pass1Printed = true);
                      },
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.print_rounded),
                label: Text(_pass1Printed
                    ? 'Reprint Front Sheets (1 & 3)'
                    : 'Print Front Sheets (1 & 3)'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() => _step = 0),
                      child: const Text('Back'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.tonalIcon(
                      onPressed: () => setState(() => _step = 2),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Done — Next Step'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        2 => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.secondary,
                  foregroundColor: scheme.onSecondary,
                ),
                onPressed: busy
                    ? null
                    : () async {
                        await widget.controller.printCalibrationPass2();
                        if (mounted) setState(() => _pass2Printed = true);
                      },
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.flip_to_back_rounded),
                label: Text(_pass2Printed
                    ? 'Reprint Back Sheets (X & Y)'
                    : 'Print Back Sheets (X & Y)'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() => _step = 1),
                      child: const Text('Back'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.tonalIcon(
                      onPressed: () => setState(() => _step = 3),
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Scan / Check Result'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        3 => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                onPressed: (_letterIsY != null && _arrowPointsDown != null)
                    ? _saveCalibrationAndContinue
                    : null,
                icon: const Icon(Icons.verified_rounded),
                label: const Text('Save & Continue'),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => setState(() => _step = 2),
                child: const Text('Back to Pass 2'),
              ),
            ],
          ),
        _ => FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(_savedProfile),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Finish & Start Printing'),
          ),
      },
    );
  }
}

class _GuideItem extends StatelessWidget {
  const _GuideItem({
    required this.number,
    required this.text,
  });

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 11,
          backgroundColor: scheme.primaryContainer,
          child: Text(
            number,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13.5, height: 1.35),
          ),
        ),
      ],
    );
  }
}

class _MiniCalSheet extends StatelessWidget {
  const _MiniCalSheet({
    required this.glyph,
    required this.badge,
    required this.accent,
  });

  final String glyph;
  final String badge;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 96,
      height: 124,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent, width: 1.8),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(Icons.arrow_upward_rounded, size: 18, color: accent),
              Icon(Icons.qr_code_2_rounded, size: 16, color: scheme.onSurface),
            ],
          ),
          Text(
            glyph,
            style: TextStyle(
              fontSize: 38,
              fontWeight: FontWeight.w900,
              height: 1,
              color: accent,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                badge,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Icon(Icons.qr_code_2_rounded, size: 14, color: scheme.onSurface),
            ],
          ),
        ],
      ),
    );
  }
}

class _VisualSheetChoice extends StatelessWidget {
  const _VisualSheetChoice({
    required this.glyph,
    required this.arrowUp,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  final String glyph;
  final bool arrowUp;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : scheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2.2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              arrowUp
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 22,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 4),
            Text(
              glyph,
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w900,
                height: 1,
                color: fg,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
