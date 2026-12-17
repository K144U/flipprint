import 'package:material_ui/material_ui.dart';

import '../../core/engine/duplex_planner.dart';
import '../../state/app_controller.dart';

enum JamRecoveryTab {
  pass1,
  pass2,
  singleSheet,
}

/// Calm, zero-waste Jam & Printer Error Recovery bottom sheet.
/// Lets the user tap the last page that printed cleanly and resumes ONLY the
/// remaining sheets — or reprints 1 single crumpled sheet.
Future<void> showJamRecoverySheet(
  BuildContext context,
  FlipPrintController controller, {
  JamRecoveryTab initialTab = JamRecoveryTab.pass2,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetCtx) {
      return _JamRecoveryContent(
        controller: controller,
        initialTab: initialTab,
      );
    },
  );
}

class _JamRecoveryContent extends StatefulWidget {
  const _JamRecoveryContent({
    required this.controller,
    required this.initialTab,
  });

  final FlipPrintController controller;
  final JamRecoveryTab initialTab;

  @override
  State<_JamRecoveryContent> createState() => _JamRecoveryContentState();
}

class _JamRecoveryContentState extends State<_JamRecoveryContent> {
  late JamRecoveryTab _tab;
  int _lastCleanPass1 = 0;
  int _lastCleanPass2 = 0;
  int _selectedSheetNumber = 1;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    final plan = widget.controller.currentPlan;
    if (plan != null) {
      _lastCleanPass1 = widget.controller.pass1CompletedCount
          .clamp(0, plan.pass1Pages.length);
      _lastCleanPass2 = widget.controller.pass2CompletedCount
          .clamp(0, plan.pass2Pages.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final plan = ctrl.currentPlan;
    final scheme = Theme.of(context).colorScheme;
    if (plan == null) return const SizedBox.shrink();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.build_circle_outlined,
                      color: scheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Printer Error / Jam Recovery',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Resume cleanly without wasting already-printed paper',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Mode Selector
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<JamRecoveryTab>(
                  segments: [
                    const ButtonSegment(
                      value: JamRecoveryTab.pass1,
                      label: Text('Front'),
                    ),
                    if (plan.needsPass2)
                      const ButtonSegment(
                        value: JamRecoveryTab.pass2,
                        label: Text('Back'),
                      ),
                    const ButtonSegment(
                      value: JamRecoveryTab.singleSheet,
                      label: Text('1 Sheet'),
                    ),
                  ],
                  selected: {
                    if (!plan.needsPass2 && _tab == JamRecoveryTab.pass2)
                      JamRecoveryTab.pass1
                    else
                      _tab,
                  },
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
              ),
              const SizedBox(height: 18),

              if (_tab == JamRecoveryTab.pass1)
                _buildPass1Recovery(context, ctrl, plan, scheme)
              else if (_tab == JamRecoveryTab.pass2 && plan.needsPass2)
                _buildPass2Recovery(context, ctrl, plan, scheme)
              else
                _buildSingleSheetRecovery(context, ctrl, plan, scheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPass1Recovery(
    BuildContext context,
    FlipPrintController ctrl,
    DuplexPlan plan,
    ColorScheme scheme,
  ) {
    final remaining = DuplexPlanner.remainingPass1Pages(
      plan,
      completedCount: _lastCleanPass1,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tap the LAST Front page that printed cleanly:',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('None printed'),
              selected: _lastCleanPass1 == 0,
              onSelected: (_) => setState(() => _lastCleanPass1 = 0),
            ),
            for (var i = 0; i < plan.pass1Pages.length; i++)
              ChoiceChip(
                label: Text(plan.pass1Pages[i].displayLabel),
                selected: _lastCleanPass1 == i + 1,
                onSelected: (_) => setState(() => _lastCleanPass1 = i + 1),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            remaining.isEmpty
                ? 'All ${plan.pass1Pages.length} front sheets already printed! You can go straight to Flip & Back Side.'
                : 'Remove any jammed sheet, keep the $_lastCleanPass1 good front ${_lastCleanPass1 == 1 ? "sheet" : "sheets"} in order, and print ONLY the remaining ${remaining.length}: '
                    '${remaining.map((p) => p.displayLabel).join(", ")}.',
            style: const TextStyle(fontSize: 13, height: 1.35),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () async {
            Navigator.of(context).pop();
            await ctrl.recoverPass1FromSheet(_lastCleanPass1);
          },
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(
            remaining.isEmpty
                ? 'Continue to Back Side (Pass 2)'
                : 'Resume Front (${remaining.length} ${remaining.length == 1 ? "sheet" : "sheets"} left)',
          ),
        ),
      ],
    );
  }

  Widget _buildPass2Recovery(
    BuildContext context,
    FlipPrintController ctrl,
    DuplexPlan plan,
    ColorScheme scheme,
  ) {
    final remaining = DuplexPlanner.remainingPass2Pages(
      plan,
      completedCount: _lastCleanPass2,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tap the LAST Back page that printed cleanly (in feed order):',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('None printed'),
              selected: _lastCleanPass2 == 0,
              onSelected: (_) => setState(() => _lastCleanPass2 = 0),
            ),
            for (var i = 0; i < plan.pass2Pages.length; i++)
              ChoiceChip(
                label: Text(
                  '${i + 1}. ${plan.pass2Pages[i].displayLabel}',
                ),
                selected: _lastCleanPass2 == i + 1,
                onSelected: (_) => setState(() => _lastCleanPass2 = i + 1),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            remaining.isEmpty
                ? 'All back pages have already printed!'
                : '1. Set aside the $_lastCleanPass2 already-finished ${_lastCleanPass2 == 1 ? "sheet" : "sheets"}.\n'
                    '2. Keep the remaining ${remaining.length} unprinted sheets in the tray.\n'
                    '3. Tap below to print ONLY: ${remaining.map((p) => p.displayLabel).join(", ")}.',
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.secondary,
            foregroundColor: scheme.onSecondary,
          ),
          onPressed: remaining.isEmpty
              ? null
              : () async {
                  Navigator.of(context).pop();
                  await ctrl.recoverPass2FromCount(_lastCleanPass2);
                },
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(
            remaining.isEmpty
                ? 'All Back Pages Printed'
                : 'Resume Back (${remaining.length} ${remaining.length == 1 ? "page" : "pages"} left)',
          ),
        ),
      ],
    );
  }

  Widget _buildSingleSheetRecovery(
    BuildContext context,
    FlipPrintController ctrl,
    DuplexPlan plan,
    ColorScheme scheme,
  ) {
    final safeSheetNum = _selectedSheetNumber.clamp(1, plan.sheets.length);
    final sheet = plan.sheets[safeSheetNum - 1];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pick the 1 crumpled / damaged sheet to reprint:',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in plan.sheets.take(30))
              ChoiceChip(
                label: Text(
                  'S${s.sheetNumber}: ${s.front.displayLabel}/${s.back.displayLabel}',
                ),
                selected: safeSheetNum == s.sheetNumber,
                onSelected: (_) =>
                    setState(() => _selectedSheetNumber = s.sheetNumber),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            sheet.back.isBlank
                ? 'Sheet ${sheet.sheetNumber} only has Front (${sheet.front.displayLabel}) with a Blank back.'
                : 'Load 1 blank sheet → Print Front (${sheet.front.displayLabel}) → Flip it → Print Back (${sheet.back.displayLabel}).',
            style: const TextStyle(fontSize: 13, height: 1.35),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () async {
                  await ctrl.reprintSingleSheet(
                    sheetNumber: sheet.sheetNumber,
                    printBack: false,
                  );
                },
                child: Text('Front (${sheet.front.displayLabel})'),
              ),
            ),
            if (!sheet.back.isBlank) ...[
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonal(
                  onPressed: () async {
                    await ctrl.reprintSingleSheet(
                      sheetNumber: sheet.sheetNumber,
                      printBack: true,
                    );
                  },
                  child: Text('Back (${sheet.back.displayLabel})'),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
