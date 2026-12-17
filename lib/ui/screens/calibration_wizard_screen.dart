import 'package:material_ui/material_ui.dart';

import '../../core/models/printer_profile.dart';
import '../../state/app_controller.dart';
import '../widgets/animated_paper_flip.dart';

/// Tactile 4-step, 2-sheet Calibration Wizard with live 3D paper-flip visual,
/// sticky bottom actions, and visual page-matching cards.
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
  int _step = 0;
  bool _pass1Printed = false;
  bool _pass2Printed = false;
  bool? _letterIsY;
  bool? _arrowPointsDown;
  bool _showSameSideTip = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveCalibration() async {
    if (_letterIsY == null || _arrowPointsDown == null) return;
    final profile = PrinterProfile.fromCalibration(
      id: 'cal_${DateTime.now().millisecondsSinceEpoch}',
      name: _nameController.text,
      letterOnBackOfSheet1IsY: _letterIsY!,
      arrowOnBackPointsDown: _arrowPointsDown!,
    );
    await widget.controller.saveCustomProfile(profile);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved calibrated printer "${profile.name}"!'),
      ),
    );
    Navigator.of(context).pop(profile);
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
            title: const Text('Calibrate Printer'),
          ),
          body: SafeArea(
            child: Column(
              children: [
                // Smooth step bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                  child: Row(
                    children: List.generate(4, (i) {
                      final active = i <= _step;
                      return Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          height: 6,
                          margin: EdgeInsets.only(right: i < 3 ? 8 : 0),
                          decoration: BoxDecoration(
                            color: active
                                ? scheme.primary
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
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    child: switch (_step) {
                      0 => _buildIntro(scheme),
                      1 => _buildPass1(scheme),
                      2 => _buildPass2(scheme),
                      _ => _buildVerify(scheme),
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

  Widget _buildIntro(ColorScheme scheme) {
    return Column(
      children: [
        const SizedBox(height: 8),
        const AnimatedPaperFlip(
          frontLabel: '1',
          backLabel: 'X',
          compact: true,
        ),
        const SizedBox(height: 18),
        Text(
          '2-Sheet Perfect Alignment',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Load 2 blank scrap sheets. FlipPrint learns your printer\'s exact flip direction and page order in 30 seconds.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Name your printer',
                hintText: 'e.g., Home HP DeskJet, Office Brother',
                prefixIcon: Icon(Icons.print_rounded),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPass1(ColorScheme scheme) {
    return Column(
      children: [
        Card(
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
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tap Print below and select your real printer. It prints 2 lightweight sheets marked "1" and "3" with UP arrows.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPass2(ColorScheme scheme) {
    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const AnimatedPaperFlip(frontLabel: '1', backLabel: 'X'),
                const SizedBox(height: 16),
                Text(
                  'Step 2 — Flip & Reload Both Sheets',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 10),
                Text(
                  '1. Take both sheets together without shuffling.\n'
                  '2. Flip the stack left-to-right so blank sides face the print head.\n'
                  '3. Place back in the tray & tap Print Back below.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVerify(ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hold Sheet "1" upright, then flip it left-to-right like turning a book page.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
        ),
        const SizedBox(height: 18),
        Text(
          '1. Which letter is on the back of Sheet "1"?',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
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
                onTap: () => setState(() => _letterIsY = false),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _VisualSheetChoice(
                glyph: 'Y',
                arrowUp: true,
                caption: 'Letter Y',
                selected: _letterIsY == true,
                onTap: () => setState(() => _letterIsY = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Text(
          '2. Which way does the arrow on that back side point?',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _VisualSheetChoice(
                glyph: _letterIsY == true ? 'Y' : 'X',
                arrowUp: true,
                caption: 'Arrow UP (upright)',
                selected: _arrowPointsDown == false,
                onTap: () => setState(() => _arrowPointsDown = false),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _VisualSheetChoice(
                glyph: _letterIsY == true ? 'Y' : 'X',
                arrowUp: false,
                caption: 'Arrow DOWN (flipped)',
                selected: _arrowPointsDown == true,
                onTap: () => setState(() => _arrowPointsDown = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton.icon(
            onPressed: () =>
                setState(() => _showSameSideTip = !_showSameSideTip),
            icon: const Icon(Icons.help_outline_rounded, size: 18),
            label: const Text('Both printed on the same side?'),
          ),
        ),
        if (_showSameSideTip)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'Your printer feeds from the opposite face! Tap Back, retry with 2 fresh sheets, and reload them face-down instead of face-up (or vice versa).',
              style: TextStyle(fontSize: 13),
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
                    ? 'Reprint Pass 1 (1 & 3)'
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
                    ? 'Reprint Pass 2 (X & Y)'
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
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: const Text('Check Result'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        _ => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                onPressed: (_letterIsY != null && _arrowPointsDown != null)
                    ? _saveCalibration
                    : null,
                icon: const Icon(Icons.verified_rounded),
                label: const Text('Save Calibrated Printer'),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => setState(() => _step = 2),
                child: const Text('Back to Pass 2'),
              ),
            ],
          ),
      },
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
          Icon(Icons.arrow_upward_rounded, size: 20, color: accent),
          Text(
            glyph,
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w900,
              height: 1,
              color: accent,
            ),
          ),
          Text(
            badge,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: scheme.onSurfaceVariant,
            ),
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
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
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
              size: 24,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 4),
            Text(
              glyph,
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w900,
                height: 1,
                color: fg,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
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
