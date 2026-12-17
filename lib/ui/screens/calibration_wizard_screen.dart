import 'package:material_ui/material_ui.dart';

import '../../core/models/printer_profile.dart';
import '../../state/app_controller.dart';
import '../widgets/paper_flip_illustration.dart';

/// 4-step, 2-sheet guided Calibration Wizard that mathematically discovers
/// ANY single-sided printer's exact paper-feed order and flip orientation.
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
        content: Text('Saved calibrated profile "${profile.name}"!'),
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
                // Step progress bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Row(
                    children: List.generate(4, (i) {
                      final active = i <= _step;
                      return Expanded(
                        child: Container(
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
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Card(
                      color: scheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline,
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
                    padding: const EdgeInsets.all(20),
                    child: switch (_step) {
                      0 => _buildStepIntro(scheme),
                      1 => _buildStepPass1(scheme, busy),
                      2 => _buildStepPass2(scheme, busy),
                      _ => _buildStepVerify(scheme),
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStepIntro(ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: scheme.primaryContainer,
                      child: Icon(Icons.tune, color: scheme.onPrimaryContainer),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '2-Sheet Perfect Alignment Test',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Every inkjet and laser printer feeds paper slightly differently. '
                  'Load 2 blank sheets (scrap paper works great!) and FlipPrint will learn '
                  'your printer\'s exact flip direction and page order in 30 seconds.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Printer Name',
                    hintText: 'e.g., Home HP DeskJet, Office Brother Laser',
                    prefixIcon: Icon(Icons.print_outlined),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => setState(() => _step = 1),
          icon: const Icon(Icons.arrow_forward),
          label: const Text('Start Calibration'),
        ),
      ],
    );
  }

  Widget _buildStepPass1(ColorScheme scheme, bool busy) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Step 1 of 3 — Print Front Test Sheets',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Tap below to print 2 lightweight test sheets on your printer:\n'
                  '• Sheet 1 prints a giant "1" with an UP arrow\n'
                  '• Sheet 2 prints a giant "3" with an UP arrow\n\n'
                  'Important: In the system print dialog, select your real physical printer (not FlipPrint) and leave copies at 1.',
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          await widget.controller.printCalibrationPass1();
                        },
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.print),
                  label: const Text('Print Calibration Pass 1 (2 sheets)'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _step = 0),
                child: const Text('Back'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton.tonalIcon(
                onPressed: () => setState(() => _step = 2),
                icon: const Icon(Icons.check),
                label: const Text('Pass 1 Printed — Next'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStepPass2(ColorScheme scheme, bool busy) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Step 2 of 3 — Flip Stack & Print Back Side',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 14),
                const PaperFlipIllustration(),
                const SizedBox(height: 14),
                const Text(
                  '1. Take both printed sheets straight from the output tray together — do NOT shuffle or reverse them.\n'
                  '2. Flip the 2-sheet stack over (left-to-right like turning a book page) so the blank side will be printed.\n'
                  '3. Place them back in the paper tray and tap below to print "X" and "Y" on the backs.',
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          await widget.controller.printCalibrationPass2();
                        },
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.print),
                  label: const Text('Print Calibration Pass 2 (X & Y)'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _step = 1),
                child: const Text('Back'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton.tonalIcon(
                onPressed: () => setState(() => _step = 3),
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Pass 2 Printed — Check Result'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStepVerify(ColorScheme scheme) {
    final canSave = _letterIsY != null && _arrowPointsDown != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Step 3 of 3 — Inspect Sheet "1"',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Hold the sheet that has "1" upright on the front, then turn it left-to-right like turning a page in a book.',
                ),
                const SizedBox(height: 18),

                // Question 1: X or Y
                Text(
                  '1. Which letter is on the back of Sheet "1"?',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ChoiceTile(
                        bigSymbol: 'X',
                        subtitle: 'Same-order feed',
                        selected: _letterIsY == false,
                        onTap: () => setState(() => _letterIsY = false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ChoiceTile(
                        bigSymbol: 'Y',
                        subtitle: 'Reverse-order feed',
                        selected: _letterIsY == true,
                        onTap: () => setState(() => _letterIsY = true),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 22),

                // Question 2: Arrow UP or DOWN
                Text(
                  '2. On that same back side, which way does the arrow point?',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ChoiceTile(
                        bigSymbol: '▲',
                        subtitle: 'Points UP (upright)',
                        selected: _arrowPointsDown == false,
                        onTap: () => setState(() => _arrowPointsDown = false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ChoiceTile(
                        bigSymbol: '▼',
                        subtitle: 'Points DOWN (upside-down)',
                        selected: _arrowPointsDown == true,
                        onTap: () => setState(() => _arrowPointsDown = true),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _showSameSideTip = !_showSameSideTip),
                  icon: const Icon(Icons.help_outline, size: 18),
                  label: const Text('Oops — both printed on the same side!'),
                ),
                if (_showSameSideTip)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'No problem! Your printer feeds from the opposite face of the paper. '
                      'Tap Back, retry with 2 fresh sheets, and when reloading the tray, '
                      'flip the stack so the printed side faces the opposite direction (face-up instead of face-down, or vice versa).',
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: canSave ? _saveCalibration : null,
          icon: const Icon(Icons.verified),
          label: const Text('Save Calibrated Printer Profile'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () => setState(() => _step = 2),
          child: const Text('Back to Pass 2'),
        ),
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.bigSymbol,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String bigSymbol;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer
              : scheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2.2 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              bigSymbol,
              style: TextStyle(
                fontSize: 38,
                fontWeight: FontWeight.w900,
                color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
