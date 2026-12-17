import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/engine/imposition_planner.dart';
import '../../core/models/printer_profile.dart';
import '../../state/app_controller.dart';
import '../widgets/animated_paper_flip.dart';
import '../widgets/jam_recovery_sheet.dart';
import '../widgets/printer_picker_sheet.dart';
import '../widgets/sheet_preview_strip.dart';

/// Streamlined 2-step Duplex Studio supporting Normal 1-Up, 2-Up (4 pages/sheet),
/// Folded Booklet, Safe Batch Chunking, Top-Sheet Guard, Optional Ink-Dry Timer,
/// Mixed-Orientation Auto-Fix, Persistent Checkpoints, and Jam Recovery.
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

  Timer? _dryTimer;
  int _drySecondsLeft = 0;
  PrintPassStage _lastObservedStage = PrintPassStage.readyForPass1;

  @override
  void initState() {
    super.initState();
    _lastObservedStage = widget.controller.stage;
  }

  @override
  void dispose() {
    _dryTimer?.cancel();
    _rangeController.dispose();
    super.dispose();
  }

  void _maybeStartDryTimer(FlipPrintController ctrl) {
    if (ctrl.stage == PrintPassStage.waitingToFlip &&
        _lastObservedStage != PrintPassStage.waitingToFlip &&
        ctrl.suggestsInkDryWait) {
      _dryTimer?.cancel();
      _drySecondsLeft = 10;
      _dryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_drySecondsLeft <= 1) {
          timer.cancel();
          setState(() => _drySecondsLeft = 0);
        } else {
          setState(() => _drySecondsLeft--);
        }
      });
    } else if (ctrl.stage != PrintPassStage.waitingToFlip && _drySecondsLeft > 0) {
      _dryTimer?.cancel();
      _drySecondsLeft = 0;
    }
    _lastObservedStage = ctrl.stage;
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    _maybeStartDryTimer(ctrl);

    final doc = ctrl.document!;
    final batch = ctrl.currentBatch;
    final plan = batch?.plan;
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
                                        ? '${ctrl.totalSelectedPagesAcrossAllBatches}p → ${ctrl.totalSheetsAcrossAllBatches} ${ctrl.totalSheetsAcrossAllBatches == 1 ? "sheet" : "sheets"}'
                                        : '${doc.pageCount} pages',
                                    bg: scheme.primaryContainer,
                                    fg: scheme.onPrimaryContainer,
                                  ),
                                  if (ctrl.totalSheetsSavedAcrossAllBatches > 0)
                                    _BadgePill(
                                      icon: Icons.eco_rounded,
                                      label:
                                          'Saves ${ctrl.totalSheetsSavedAcrossAllBatches}',
                                      bg: scheme.secondaryContainer,
                                      fg: scheme.onSecondaryContainer,
                                    ),
                                  _BadgePill(
                                    icon: Icons.bookmark_added_rounded,
                                    label: 'Checkpoint',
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

                // Safe Batch Banner (when split into multiple batches)
                if (batch != null && batch.totalBatches > 1) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.view_agenda_rounded,
                          size: 18,
                          color: scheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Safe Batch ${batch.batchNumber} of ${batch.totalBatches}  •  ${batch.pageSpanLabel} (${plan!.totalSheets} sheets)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // 2. Clean 2-step indicator
                if (plan != null && !plan.isSinglePassOnly) ...[
                  const SizedBox(height: 12),
                  _TwoStepBar(stage: ctrl.stage),
                ],

                const SizedBox(height: 14),

                // 3. Focused Stage Content
                if (ctrl.stage == PrintPassStage.readyForPass1)
                  _buildPass1Content(context, ctrl, doc.pageCount, plan, profile)
                else if (ctrl.stage == PrintPassStage.waitingToFlip &&
                    plan != null)
                  _buildFlipContent(context, ctrl, plan, profile)
                else if (plan != null)
                  _buildCompletedContent(context, ctrl, batch!, plan),
              ],
            ),
          ),
        ),

        // 4. Sticky Bottom Action Bar
        if (plan != null)
          _buildStickyBottomBar(context, ctrl, batch!, plan, scheme),
      ],
    );
  }

  Widget _buildPass1Content(
    BuildContext context,
    FlipPrintController ctrl,
    int totalPages,
    ImposedDuplexPlan? plan,
    PrinterProfile profile,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isLongEdge = ctrl.bindingEdge == BindingEdge.longEdge;
    final doc = ctrl.document!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Compact Quick-Controls Chips
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            // Layout mode (1-Up / 2-Up / Booklet)
            ActionChip(
              onPressed: () => _showLayoutPickerSheet(context, ctrl),
              avatar: Icon(
                ctrl.impositionMode == ImpositionMode.booklet
                    ? Icons.auto_stories_rounded
                    : ctrl.impositionMode == ImpositionMode.twoUp
                        ? Icons.grid_view_rounded
                        : Icons.crop_portrait_rounded,
                size: 16,
                color: scheme.primary,
              ),
              label: Text(
                'Layout: ${ctrl.impositionMode.shortLabel}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              backgroundColor: scheme.surface,
            ),

            // Safe Batch chip (hidden for booklet since booklets must stay 1 signature)
            if (ctrl.impositionMode != ImpositionMode.booklet)
              ActionChip(
                onPressed: () => _showBatchPickerSheet(context, ctrl),
                avatar: Icon(
                  Icons.view_agenda_outlined,
                  size: 16,
                  color: ctrl.maxSheetsPerBatch != null
                      ? scheme.secondary
                      : scheme.primary,
                ),
                label: Text(
                  ctrl.maxSheetsPerBatch == null
                      ? 'Batch: All'
                      : 'Batch: ${ctrl.maxSheetsPerBatch} sheets',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                backgroundColor: scheme.surface,
              ),

            // Flip style chip (auto-managed in Booklet mode)
            if (ctrl.impositionMode != ImpositionMode.booklet)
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

            // Optional page range chip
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

        // Smart suggestion banner for large PDFs (>12 sheets)
        if (ctrl.shouldSuggestBatching) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.shield_outlined,
                    size: 18, color: scheme.onSecondaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Large job (${ctrl.totalSheetsAcrossAllBatches} sheets) — use Safe Batches of 10 to prevent jams?',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => ctrl.setMaxSheetsPerBatch(10),
                  child: const Text('Use 10/batch'),
                ),
              ],
            ),
          ),
        ],

        // Smart suggestion banner for mixed portrait/landscape PDFs
        if (doc.hasMixedOrientations &&
            ctrl.impositionMode == ImpositionMode.normal) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.screen_rotation_alt_rounded,
                    size: 18, color: scheme.onPrimaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mixed portrait & landscape pages — auto-rotate upright?',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                Switch(
                  value: ctrl.autoAlignLandscape,
                  onChanged: ctrl.setAutoAlignLandscape,
                ),
              ],
            ),
          ),
        ],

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
          const SizedBox(height: 16),
          Row(
            children: [
              Text(
                plan.mode == ImpositionMode.booklet
                    ? 'Booklet sheets (fold in half)'
                    : 'How sheets will print',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  'Front: ${plan.pass1SequenceSummary}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SheetPreviewStrip(plan: plan, highlightBack: false),
        ],
      ],
    );
  }

  Widget _buildFlipContent(
    BuildContext context,
    FlipPrintController ctrl,
    ImposedDuplexPlan plan,
    PrinterProfile profile,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final verticalFlip = plan.bindingEdge == BindingEdge.shortEdge;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top-Sheet Sanity Guard! Catches wrong-order reloads before wasting paper!
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Icon(Icons.visibility_rounded, color: scheme.primary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Top-Sheet Check: Make sure "${plan.expectedFirstFeedFrontLabel}" is the sheet that will feed FIRST into your printer.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.onPrimaryContainer,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Optional Ink-Dry Countdown pill (non-blocking)
        if (_drySecondsLeft > 0) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.secondary.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                Icon(Icons.timer_outlined, size: 18, color: scheme.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ink drying tip: wait ${_drySecondsLeft}s to avoid smudging or double-feeds (tap Print anytime).',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              children: [
                AnimatedPaperFlip(
                  frontLabel: plan.mode == ImpositionMode.normal ? '1' : '1|2',
                  backLabel: plan.mode == ImpositionMode.normal ? '2' : '3|4',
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
                  text: plan.hasBlankBackSheet &&
                          !plan.shouldRemoveLastSheetBeforePass2
                      ? 'Keep ALL ${plan.totalSheets} sheets together — do not remove the last page'
                      : 'Take the whole printed stack together without shuffling',
                ),
                const SizedBox(height: 8),
                _StepBullet(
                  icon: Icons.flip_rounded,
                  text: verticalFlip
                      ? 'Flip the stack along the short edge so blank sides face the print head'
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

        const SizedBox(height: 14),
        Row(
          children: [
            Text(
              'Back side order',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                plan.pass2SequenceSummary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.secondary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SheetPreviewStrip(plan: plan, highlightBack: true),
      ],
    );
  }

  Widget _buildCompletedContent(
    BuildContext context,
    FlipPrintController ctrl,
    PrintBatch batch,
    ImposedDuplexPlan plan,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final hasNextBatch = ctrl.hasMoreBatches;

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
                hasNextBatch ? Icons.layers_rounded : Icons.check_rounded,
                size: 36,
                color: scheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasNextBatch
                  ? 'Batch ${batch.batchNumber} of ${batch.totalBatches} Done!'
                  : plan.mode == ImpositionMode.booklet
                      ? 'Booklet Ready to Fold!'
                      : '2-Sided Print Complete!',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              hasNextBatch
                  ? 'Set this finished stack aside neatly, then tap below to start Batch ${batch.batchNumber + 1} of ${batch.totalBatches}.'
                  : plan.mode == ImpositionMode.booklet
                      ? 'Stack your ${plan.totalSheets} sheets together and fold along the center tick marks to read like a book!'
                      : ctrl.totalSheetsSavedAcrossAllBatches > 0
                          ? '${ctrl.totalSelectedPagesAcrossAllBatches} pages printed on just ${ctrl.totalSheetsAcrossAllBatches} sheets — you saved ${ctrl.totalSheetsSavedAcrossAllBatches} sheets of paper!'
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
    PrintBatch batch,
    ImposedDuplexPlan plan,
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
                      : plan.isSinglePassOnly
                          ? 'Print ${plan.pass1Sides.length} ${plan.pass1Sides.length == 1 ? "Sheet" : "Sheets"}'
                          : ctrl.pass1CompletedCount > 0 &&
                                  ctrl.pass1CompletedCount <
                                      plan.pass1Sides.length
                              ? 'Resume Front · ${plan.pass1Sides.length - ctrl.pass1CompletedCount} left'
                              : 'Print Front Side · ${plan.pass1Sides.length} ${plan.pass1Sides.length == 1 ? "sheet" : "sheets"}',
                ),
              ),
              if (!plan.isSinglePassOnly) ...[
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
                  label: const Text('Printer Jammed / Resume From Sheet?'),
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
                              ctrl.pass2CompletedCount < plan.pass2Sides.length
                          ? 'Resume Back · ${plan.pass2Sides.length - ctrl.pass2CompletedCount} left'
                          : 'Print Back Side · ${plan.pass2Sides.length} ${plan.pass2Sides.length == 1 ? "side" : "sides"}',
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
        PrintPassStage.completed => Row(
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
                  label: const Text('Jam / Fix'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ctrl.hasMoreBatches
                    ? FilledButton.icon(
                        onPressed: ctrl.advanceToNextBatch,
                        icon: const Icon(Icons.arrow_forward_rounded),
                        label: Text(
                          'Next Batch (${batch.batchNumber + 1}/${batch.totalBatches})',
                        ),
                      )
                    : FilledButton.icon(
                        onPressed: ctrl.markJobFullyFinished,
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('All Good — Done'),
                      ),
              ),
            ],
          ),
      },
    );
  }

  Future<void> _showLayoutPickerSheet(
    BuildContext context,
    FlipPrintController ctrl,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Page Layout Mode',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                for (final mode in ImpositionMode.values) ...[
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    tileColor: ctrl.impositionMode == mode
                        ? scheme.primaryContainer.withValues(alpha: 0.6)
                        : null,
                    leading: Icon(
                      mode == ImpositionMode.booklet
                          ? Icons.auto_stories_rounded
                          : mode == ImpositionMode.twoUp
                              ? Icons.grid_view_rounded
                              : Icons.crop_portrait_rounded,
                      color: scheme.primary,
                    ),
                    title: Text(
                      mode.title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(mode.subtitle),
                    trailing: ctrl.impositionMode == mode
                        ? Icon(Icons.check_circle_rounded, color: scheme.primary)
                        : null,
                    onTap: () {
                      ctrl.setImpositionMode(mode);
                      Navigator.of(ctx).pop();
                    },
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showBatchPickerSheet(
    BuildContext context,
    FlipPrintController ctrl,
  ) {
    final options = <(int?, String, String)>[
      (null, 'All at once', 'Print the entire PDF in a single Front + Back pass'),
      (5, '5 sheets per batch', 'Extra-safe for curled or thick paper'),
      (10, '10 sheets per batch (Recommended)', 'Ideal for 20+ page notes & textbooks'),
      (20, '20 sheets per batch', 'Faster batching for reliable laser printers'),
    ];

    return showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Safe Batch Size',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Splitting big PDFs into smaller stacks stops double-feeds from ruining the whole document.',
                  style: Theme.of(ctx)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                for (final (size, title, sub) in options) ...[
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    tileColor: ctrl.maxSheetsPerBatch == size
                        ? scheme.secondaryContainer.withValues(alpha: 0.6)
                        : null,
                    title: Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(sub),
                    trailing: ctrl.maxSheetsPerBatch == size
                        ? Icon(Icons.check_circle_rounded,
                            color: scheme.secondary)
                        : null,
                    onTap: () {
                      ctrl.setMaxSheetsPerBatch(size);
                      Navigator.of(ctx).pop();
                    },
                  ),
                  const SizedBox(height: 4),
                ],
              ],
            ),
          ),
        );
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
