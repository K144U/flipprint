import 'package:material_ui/material_ui.dart';

import '../../core/engine/duplex_planner.dart';
import '../../core/models/printer_profile.dart';
import '../../state/app_controller.dart';
import '../widgets/paper_flip_illustration.dart';
import 'calibration_wizard_screen.dart';
import 'profiles_screen.dart';

/// Main interactive 2-pass manual duplex printing studio shown whenever a PDF
/// is loaded (from Picker, WhatsApp, Google Drive, or Android Print Menu).
class DuplexJobView extends StatefulWidget {
  const DuplexJobView({
    super.key,
    required this.controller,
  });

  final FlipPrintController controller;

  @override
  State<DuplexJobView> createState() => _DuplexJobViewState();
}

class _DuplexJobViewState extends State<DuplexJobView> {
  final _rangeController = TextEditingController();
  bool _showBlueprint = false;

  @override
  void dispose() {
    _rangeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final doc = ctrl.document!;
    final plan = ctrl.currentPlan;
    final profile = ctrl.activeProfile;
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (ctrl.incomingSourceLabel != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.bolt,
                  size: 18,
                  color: scheme.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ctrl.incomingSourceLabel!,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 1. Document Summary Card with native page-1 thumbnail
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 66,
                  height: 88,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.8),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ctrl.firstPageThumbnail != null
                      ? Image.memory(
                          ctrl.firstPageThumbnail!,
                          fit: BoxFit.cover,
                        )
                      : Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 32,
                          color: scheme.primary,
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        doc.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${doc.pageCount} ${doc.pageCount == 1 ? "page" : "pages"}'
                        '${plan != null ? "  •  ${plan.totalSheets} ${plan.totalSheets == 1 ? "sheet" : "sheets"} needed" : ""}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                      if (plan != null && plan.sheetsSaved > 0) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.eco_outlined,
                                size: 14,
                                color: scheme.onSecondaryContainer,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Saves ${plan.sheetsSaved} ${plan.sheetsSaved == 1 ? "sheet" : "sheets"}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close PDF',
                  onPressed: ctrl.closeDocument,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Active Print Stage Card (Pass 1 -> Flip -> Pass 2 -> Done)
        if (plan != null) _buildStageCard(context, ctrl, plan, profile, scheme),
        const SizedBox(height: 14),

        // 3. Printer Profile & Binding Settings Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Print Setup',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                CalibrationWizardScreen(controller: ctrl),
                          ),
                        );
                      },
                      icon: const Icon(Icons.tune, size: 16),
                      label: const Text('Calibrate'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Printer Profile selector tile
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProfilesScreen(controller: ctrl),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.print_outlined, color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      profile.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (profile.isCalibrated) ...[
                                    const SizedBox(width: 6),
                                    Icon(
                                      Icons.verified,
                                      size: 16,
                                      color: scheme.secondary,
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                profile.description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Binding Edge toggle
                Text(
                  'Flip Style',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<BindingEdge>(
                    segments: const [
                      ButtonSegment(
                        value: BindingEdge.longEdge,
                        icon: Icon(Icons.menu_book_outlined),
                        label: Text('Book (Long)'),
                      ),
                      ButtonSegment(
                        value: BindingEdge.shortEdge,
                        icon: Icon(Icons.calendar_today_outlined),
                        label: Text('Flip-Up (Short)'),
                      ),
                    ],
                    selected: {ctrl.bindingEdge},
                    onSelectionChanged: (values) {
                      ctrl.setBindingEdge(values.first);
                    },
                  ),
                ),

                const SizedBox(height: 16),

                // Optional Page Range
                TextField(
                  controller: _rangeController,
                  onChanged: ctrl.setPageRangeInput,
                  decoration: InputDecoration(
                    labelText: 'Page Range (optional)',
                    hintText: 'All pages (1–${doc.pageCount}) or e.g. 1-4, 7',
                    errorText: ctrl.pageRangeError,
                    prefixIcon: const Icon(Icons.filter_list),
                    suffixIcon: ctrl.pageRangeInput.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _rangeController.clear();
                              ctrl.setPageRangeInput('');
                            },
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ),

        // 4. Expandable Sheet-by-Sheet Duplex Blueprint
        if (plan != null) ...[
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.layers_outlined, color: scheme.primary),
                  title: const Text(
                    'Sheet-by-Sheet Print Blueprint',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'Pass 1: [${plan.pass1SequenceSummary}]'
                    '${plan.needsPass2 ? "\nPass 2: [${plan.pass2SequenceSummary}]" : ""}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Icon(
                    _showBlueprint ? Icons.expand_less : Icons.expand_more,
                  ),
                  onTap: () => setState(() => _showBlueprint = !_showBlueprint),
                ),
                if (_showBlueprint) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (plan.pass2RotationDegrees == 180)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                Icon(Icons.rotate_right,
                                    size: 16, color: scheme.secondary),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Pass 2 pages are automatically rotated 180° for your printer & binding.',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final sheet in plan.sheets.take(24))
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest
                                      .withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Sheet ${sheet.sheetNumber}:  '
                                  '${sheet.front.displayLabel} / ${sheet.back.displayLabel}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (plan.sheets.length > 24)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              '…and ${plan.sheets.length - 24} more sheets',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStageCard(
    BuildContext context,
    FlipPrintController ctrl,
    DuplexPlan plan,
    PrinterProfile profile,
    ColorScheme scheme,
  ) {
    final busy = ctrl.isBusy;

    switch (ctrl.stage) {
      case PrintPassStage.readyForPass1:
        return Card(
          color: scheme.primaryContainer.withValues(alpha: 0.32),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _StepBadge(
                      label: plan.isSinglePage ? '1 PAGE' : 'PASS 1 OF 2',
                      color: scheme.primary,
                      textColor: scheme.onPrimary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        plan.isSinglePage
                            ? 'Single-sided print ready'
                            : 'Print Front Side first',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  plan.isSinglePage
                      ? 'This document only has 1 page — no flip pass needed.'
                      : 'Loads ${plan.pass1Pages.length} front ${plan.pass1Pages.length == 1 ? "page" : "pages"} '
                          '(${plan.pass1SequenceSummary}). '
                          'Choose your real printer inside the print dialog.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: busy ? null : ctrl.printPass1,
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.print),
                  label: Text(
                    busy
                        ? (ctrl.busyMessage ?? 'Preparing…')
                        : plan.isSinglePage
                            ? 'Print 1 Page'
                            : 'Print Front Side (${plan.pass1Pages.length} ${plan.pass1Pages.length == 1 ? "sheet" : "sheets"})',
                  ),
                ),
              ],
            ),
          ),
        );

      case PrintPassStage.waitingToFlip:
        return Card(
          color: scheme.secondaryContainer.withValues(alpha: 0.35),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _StepBadge(
                      label: 'PASS 2 OF 2',
                      color: scheme.secondary,
                      textColor: scheme.onSecondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        profile.reinsertHeadline,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                PaperFlipIllustration(
                  rotate180: plan.pass2RotationDegrees == 180,
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < profile.reinsertSteps.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${i + 1}. ',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Expanded(child: Text(profile.reinsertSteps[i])),
                      ],
                    ),
                  ),

                // Smart odd-page padding explanation
                if (plan.hasOddPageCount) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surface.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            plan.shouldRemoveLastSheetBeforePass2
                                ? 'Odd page count: remove the last printed sheet before reloading the stack.'
                                : 'Odd page count handled automatically: keep ALL ${plan.totalSheets} sheets in the stack — FlipPrint inserted a smart Blank page so every back lands on the right front.',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: busy ? null : ctrl.printPass2,
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.flip),
                  label: Text(
                    busy
                        ? (ctrl.busyMessage ?? 'Preparing…')
                        : 'Print Back Side (${plan.pass2Pages.length} ${plan.pass2Pages.length == 1 ? "page" : "pages"})',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : ctrl.resetStageToPass1,
                  icon: const Icon(Icons.replay, size: 18),
                  label: const Text('Reprint Front Side (Pass 1)'),
                ),
              ],
            ),
          ),
        );

      case PrintPassStage.completed:
        return Card(
          color: scheme.secondaryContainer.withValues(alpha: 0.45),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.check_circle, color: scheme.secondary, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '2-Sided Print Sent!',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  plan.sheetsSaved > 0
                      ? 'Printed ${plan.totalSelectedPages} pages on just ${plan.totalSheets} sheets — saving ${plan.sheetsSaved} ${plan.sheetsSaved == 1 ? "sheet" : "sheets"} of paper.'
                      : 'Your document has been sent to the printer.',
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: ctrl.resetStageToPass1,
                        child: const Text('Print Again'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: ctrl.pickPdfFromDevice,
                        child: const Text('Next PDF'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
    }
  }
}

class _StepBadge extends StatelessWidget {
  const _StepBadge({
    required this.label,
    required this.color,
    required this.textColor,
  });

  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}
