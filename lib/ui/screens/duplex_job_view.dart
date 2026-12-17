import 'package:material_ui/material_ui.dart';

import '../../core/engine/duplex_planner.dart';
import '../../core/models/printer_profile.dart';
import '../../state/app_controller.dart';
import '../widgets/animated_paper_flip.dart';
import '../widgets/jam_recovery_sheet.dart';
import '../widgets/printer_picker_sheet.dart';
import '../widgets/sheet_preview_strip.dart';

/// Streamlined, zero-clutter 2-step Duplex Printing Studio with a sticky
/// thumb-friendly primary action bar at the bottom.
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
  bool _showPageRangeEditor = false;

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

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Compact Document Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 70,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color:
                                  scheme.outlineVariant.withValues(alpha: 0.7),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ctrl.firstPageThumbnail != null
                              ? Image.memory(
                                  ctrl.firstPageThumbnail!,
                                  fit: BoxFit.cover,
                                )
                              : Icon(
                                  Icons.picture_as_pdf_rounded,
                                  color: scheme.primary,
                                  size: 26,
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                doc.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _BadgePill(
                                    label: plan != null
                                        ? '${plan.totalSelectedPages}p → ${plan.totalSheets} ${plan.totalSheets == 1 ? "sheet" : "sheets"}'
                                        : '${doc.pageCount} pages',
                                    bg: scheme.primaryContainer,
                                    fg: scheme.onPrimaryContainer,
                                  ),
                                  if (plan != null && plan.sheetsSaved > 0)
                                    _BadgePill(
                                      icon: Icons.eco_rounded,
                                      label: 'Saves ${plan.sheetsSaved}',
                                      bg: scheme.secondaryContainer,
                                      fg: scheme.onSecondaryContainer,
                                    ),
                                  _BadgePill(
                                    icon: Icons.bookmark_added_rounded,
                                    label: 'Checkpoint Saved',
                                    bg: scheme.surfaceContainerHighest,
                                    fg: scheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close PDF',
                          onPressed: ctrl.closeDocument,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                ),

                // 2. Clean 2-step indicator (only for multi-page docs)
                if (plan != null && !plan.isSinglePage) ...[
                  const SizedBox(height: 14),
                  _TwoStepBar(stage: ctrl.stage),
                ],

                const SizedBox(height: 14),

                // 3. Focused Stage Content
                if (ctrl.stage == PrintPassStage.readyForPass1)
                  _buildPass1Content(context, ctrl, doc.pageCount, plan, profile)
                else if (ctrl.stage == PrintPassStage.waitingToFlip &&
                    plan != null)
                  _buildFlipContent(context, plan, profile)
                else if (plan != null)
                  _buildCompletedContent(context, plan),
              ],
            ),
          ),
        ),

        // 4. Sticky Bottom Action Bar (always within thumb reach!)
        if (plan != null) _buildStickyBottomBar(context, ctrl, plan, scheme),
      ],
    );
  }

  Widget _buildPass1Content(
    BuildContext context,
    FlipPrintController ctrl,
    int totalPages,
    DuplexPlan? plan,
    PrinterProfile profile,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isLongEdge = ctrl.bindingEdge == BindingEdge.longEdge;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Quick Controls Strip (compact chips — no wall of controls!)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            // Binding toggle chip
            ActionChip(
              onPressed: () => ctrl.setBindingEdge(
                isLongEdge ? BindingEdge.shortEdge : BindingEdge.longEdge,
              ),
              avatar: Icon(
                isLongEdge
                    ? Icons.menu_book_rounded
                    : Icons.calendar_today_rounded,
                size: 16,
                color: scheme.primary,
              ),
              label: Text(
                isLongEdge ? 'Flip: Book' : 'Flip: Notepad',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              backgroundColor: scheme.surface,
            ),

            // Printer profile quick switcher chip
            ActionChip(
              onPressed: () => showPrinterPickerSheet(context, ctrl),
              avatar: Icon(
                profile.isCalibrated
                    ? Icons.verified_rounded
                    : Icons.print_rounded,
                size: 16,
                color:
                    profile.isCalibrated ? scheme.secondary : scheme.primary,
              ),
              label: Text(
                profile.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              backgroundColor: scheme.surface,
            ),

            // Optional page range toggle chip
            FilterChip(
              selected: _showPageRangeEditor || ctrl.pageRangeInput.isNotEmpty,
              onSelected: (v) => setState(() => _showPageRangeEditor = v),
              avatar: const Icon(Icons.filter_list_rounded, size: 16),
              label: Text(
                ctrl.pageRangeInput.isEmpty
                    ? 'All pages'
                    : 'Pages: ${ctrl.pageRangeInput}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),

        if (_showPageRangeEditor || ctrl.pageRangeError != null) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _rangeController,
            onChanged: ctrl.setPageRangeInput,
            decoration: InputDecoration(
              labelText: 'Custom pages (1–$totalPages)',
              hintText: 'e.g. 1-4, 7',
              errorText: ctrl.pageRangeError,
              suffixIcon: ctrl.pageRangeInput.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _rangeController.clear();
                        ctrl.setPageRangeInput('');
                      },
                    )
                  : null,
            ),
          ),
        ],

        if (plan != null) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Text(
                'How sheets will print',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const Spacer(),
              Text(
                'Front: ${plan.pass1SequenceSummary}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SheetPreviewStrip(plan: plan, highlightBack: false),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 19, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    plan.isSinglePage
                        ? 'Only 1 page selected — prints straight away in a single pass.'
                        : 'Step 1 prints Front sides only. Pick your real printer in the print dialog, then FlipPrint will guide you to flip the stack.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFlipContent(
    BuildContext context,
    DuplexPlan plan,
    PrinterProfile profile,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final verticalFlip = plan.bindingEdge == BindingEdge.shortEdge;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              children: [
                AnimatedPaperFlip(
                  frontLabel: '1',
                  backLabel: plan.totalSelectedPages >= 2 ? '2' : '—',
                  verticalFlip: verticalFlip,
                  rotateBack180: plan.pass2RotationDegrees == 180,
                ),
                const SizedBox(height: 16),
                Text(
                  profile.reinsertHeadline,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                _StepBullet(
                  icon: Icons.layers_rounded,
                  text: plan.hasOddPageCount &&
                          !plan.shouldRemoveLastSheetBeforePass2
                      ? 'Keep ALL ${plan.totalSheets} sheets together — do not remove the last page'
                      : 'Take the whole printed stack together without shuffling',
                ),
                const SizedBox(height: 8),
                _StepBullet(
                  icon: Icons.flip_rounded,
                  text: verticalFlip
                      ? 'Flip the stack bottom-to-top so blank sides face the print head'
                      : 'Flip the stack left-to-right like turning a book page',
                ),
                const SizedBox(height: 8),
                const _StepBullet(
                  icon: Icons.print_rounded,
                  text: 'Place back in the paper tray and tap Print Back Side',
                ),
              ],
            ),
          ),
        ),

        if (plan.hasOddPageCount) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: scheme.onSecondaryContainer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    plan.shouldRemoveLastSheetBeforePass2
                        ? 'Odd page count: remove the last printed sheet before reloading.'
                        : 'Odd page count handled automatically — a smart Blank back keeps every page aligned.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),
        Row(
          children: [
            Text(
              'Back side order',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const Spacer(),
            Text(
              plan.pass2SequenceSummary,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.secondary,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SheetPreviewStrip(plan: plan, highlightBack: true),
      ],
    );
  }

  Widget _buildCompletedContent(BuildContext context, DuplexPlan plan) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_rounded,
                size: 36,
                color: scheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '2-Sided Print Complete!',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              plan.sheetsSaved > 0
                  ? '${plan.totalSelectedPages} pages printed on just ${plan.totalSheets} sheets — you saved ${plan.sheetsSaved} ${plan.sheetsSaved == 1 ? "sheet" : "sheets"} of paper.'
                  : 'Your document has been sent to your printer.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStickyBottomBar(
    BuildContext context,
    FlipPrintController ctrl,
    DuplexPlan plan,
    ColorScheme scheme,
  ) {
    final busy = ctrl.isBusy;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: switch (ctrl.stage) {
        PrintPassStage.readyForPass1 => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                onPressed: busy ? null : ctrl.printPass1,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.print_rounded),
                label: Text(
                  busy
                      ? (ctrl.busyMessage ?? 'Preparing…')
                      : plan.isSinglePage
                          ? 'Print 1 Page'
                          : ctrl.pass1CompletedCount > 0 &&
                                  ctrl.pass1CompletedCount <
                                      plan.pass1Pages.length
                              ? 'Resume Front · ${plan.pass1Pages.length - ctrl.pass1CompletedCount} left'
                              : 'Print Front Side · ${plan.pass1Pages.length} ${plan.pass1Pages.length == 1 ? "sheet" : "sheets"}',
                ),
              ),
              if (!plan.isSinglePage) ...[
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => showJamRecoverySheet(
                            context,
                            ctrl,
                            initialTab: JamRecoveryTab.pass1,
                          ),
                  icon: const Icon(Icons.build_circle_outlined, size: 17),
                  label: const Text('Printer Jammed / Start From Specific Sheet?'),
                ),
              ],
            ],
          ),
        PrintPassStage.waitingToFlip => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.secondary,
                  foregroundColor: scheme.onSecondary,
                ),
                onPressed: busy ? null : ctrl.printPass2,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.flip_to_back_rounded),
                label: Text(
                  busy
                      ? (ctrl.busyMessage ?? 'Preparing…')
                      : ctrl.pass2CompletedCount > 0 &&
                              ctrl.pass2CompletedCount < plan.pass2Pages.length
                          ? 'Resume Back · ${plan.pass2Pages.length - ctrl.pass2CompletedCount} left'
                          : 'Print Back Side · ${plan.pass2Pages.length} ${plan.pass2Pages.length == 1 ? "page" : "pages"}',
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: busy
                        ? null
                        : () => showJamRecoverySheet(
                              context,
                              ctrl,
                              initialTab: JamRecoveryTab.pass1,
                            ),
                    icon: const Icon(Icons.build_circle_outlined, size: 17),
                    label: const Text('Printer Jammed?'),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: busy ? null : ctrl.resetStageToPass1,
                    icon: const Icon(Icons.replay_rounded, size: 17),
                    label: const Text('Reprint Front'),
                  ),
                ],
              ),
            ],
          ),
        PrintPassStage.completed => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showJamRecoverySheet(
                        context,
                        ctrl,
                        initialTab: plan.needsPass2
                            ? JamRecoveryTab.pass2
                            : JamRecoveryTab.singleSheet,
                      ),
                      icon: const Icon(Icons.build_circle_outlined, size: 18),
                      label: const Text('Jam / Fix Sheet'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: ctrl.markJobFullyFinished,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('All Good — Done'),
                    ),
                  ),
                ],
              ),
            ],
          ),
      },
    );
  }
}

class _TwoStepBar extends StatelessWidget {
  const _TwoStepBar({required this.stage});

  final PrintPassStage stage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final step1Done = stage != PrintPassStage.readyForPass1;
    final step2Active = stage == PrintPassStage.waitingToFlip;
    final step2Done = stage == PrintPassStage.completed;

    return Row(
      children: [
        Expanded(
          child: _StepPill(
            index: '1',
            label: 'Front Side',
            active: stage == PrintPassStage.readyForPass1,
            done: step1Done,
            activeColor: scheme.primary,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Icon(
            Icons.arrow_forward_rounded,
            size: 16,
            color: step1Done ? scheme.secondary : scheme.outline,
          ),
        ),
        Expanded(
          child: _StepPill(
            index: '2',
            label: 'Flip & Back',
            active: step2Active,
            done: step2Done,
            activeColor: scheme.secondary,
          ),
        ),
      ],
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.index,
    required this.label,
    required this.active,
    required this.done,
    required this.activeColor,
  });

  final String index;
  final String label;
  final bool active;
  final bool done;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final highlighted = active || done;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: highlighted
            ? activeColor.withValues(alpha: 0.12)
            : scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlighted
              ? activeColor
              : scheme.outlineVariant.withValues(alpha: 0.5),
          width: active ? 1.8 : 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: highlighted ? activeColor : scheme.outlineVariant,
            child: done
                ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                : Text(
                    index,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: highlighted ? activeColor : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    this.icon,
    required this.label,
    required this.bg,
    required this.fg,
  });

  final IconData? icon;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepBullet extends StatelessWidget {
  const _StepBullet({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: scheme.secondary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13.5, height: 1.3),
          ),
        ),
      ],
    );
  }
}
