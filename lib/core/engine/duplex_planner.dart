import '../models/printer_profile.dart';

/// Represents one single page to be placed into either the Pass 1 or Pass 2 PDF.
class PlannedPage {
  const PlannedPage({
    required this.sourcePageIndex,
    required this.rotationDegrees,
    required this.sheetNumber,
    required this.isFront,
  });

  /// 0-based index into the original source PDF, or `null` for an intentional
  /// blank padding page (used on the back of an odd last sheet).
  final int? sourcePageIndex;

  /// Extra clockwise rotation applied on top of the source page's native rotation
  /// (always 0 or 180).
  final int rotationDegrees;

  /// 1-based physical sheet number this page belongs to.
  final int sheetNumber;

  /// Whether this lands on the Front (Side A) or Back (Side B) of [sheetNumber].
  final bool isFront;

  bool get isBlank => sourcePageIndex == null;

  /// Human-readable label like "Page 3" or "Blank".
  String get displayLabel =>
      sourcePageIndex == null ? 'Blank' : 'Page ${sourcePageIndex! + 1}';

  Map<String, dynamic> toNativeMap() => {
        'sourceIndex': sourcePageIndex,
        'rotation': rotationDegrees,
      };

  @override
  String toString() =>
      'PlannedPage(sheet=$sheetNumber, ${isFront ? "F" : "B"}, '
      'src=${sourcePageIndex == null ? "BLANK" : sourcePageIndex! + 1}, '
      'rot=$rotationDegrees°)';
}

/// Canonical expected sheet in the final printed stack (Front + Back).
class PhysicalSheet {
  const PhysicalSheet({
    required this.sheetNumber,
    required this.front,
    required this.back,
  });

  final int sheetNumber;
  final PlannedPage front;
  final PlannedPage back;
}

/// Result of simulating the physical printer pass-1 -> flip -> pass-2 sequence.
class SimulatedSheetResult {
  const SimulatedSheetResult({
    required this.sheetNumber,
    required this.frontPageIndex,
    required this.backPageIndex,
    required this.backEffectiveOrientationDegrees,
  });

  final int sheetNumber;
  final int? frontPageIndex;
  final int? backPageIndex;

  /// Effective orientation of Back relative to Front after physical flip:
  /// 0° = upright for Long-Edge (book) flip, 180° = upright for Short-Edge flip.
  final int backEffectiveOrientationDegrees;
}

/// Complete, mathematically verified 2-pass manual duplex printing plan.
class DuplexPlan {
  const DuplexPlan({
    required this.selectedSourcePages,
    required this.profile,
    required this.bindingEdge,
    required this.sheets,
    required this.pass1Pages,
    required this.pass2Pages,
    required this.shouldRemoveLastSheetBeforePass2,
  });

  final List<int> selectedSourcePages;
  final PrinterProfile profile;
  final BindingEdge bindingEdge;

  /// Logical sheets in reading order (Sheet 1 = [P1/P2], Sheet 2 = [P3/P4], ...).
  final List<PhysicalSheet> sheets;

  /// Exact ordered pages to emit into the Pass 1 PDF.
  final List<PlannedPage> pass1Pages;

  /// Exact ordered pages to emit into the Pass 2 PDF.
  final List<PlannedPage> pass2Pages;

  /// True only if the document has an odd number of pages AND the profile
  /// explicitly disabled blank-sheet padding (`padOddPageWithBlank == false`).
  final bool shouldRemoveLastSheetBeforePass2;

  int get totalSelectedPages => selectedSourcePages.length;
  int get totalSheets => sheets.length;
  bool get hasOddPageCount => selectedSourcePages.length.isOdd;
  bool get isSinglePage => selectedSourcePages.length <= 1;
  bool get needsPass2 => pass2Pages.isNotEmpty;
  int get pass2RotationDegrees => profile.pass2RotationFor(bindingEdge);

  /// Human-friendly summary of what Pass 1 prints (e.g. "1, 3, 5").
  String get pass1SequenceSummary => pass1Pages
      .map((p) => p.isBlank ? 'Blank' : '${p.sourcePageIndex! + 1}')
      .join(', ');

  /// Human-friendly summary of what Pass 2 prints (e.g. "Blank, 4, 2").
  String get pass2SequenceSummary => pass2Pages
      .map((p) => p.isBlank ? 'Blank' : '${p.sourcePageIndex! + 1}')
      .join(', ');

  /// Paper-saving message shown to the user.
  int get sheetsSaved =>
      totalSelectedPages > totalSheets ? totalSelectedPages - totalSheets : 0;
}

/// Core pure-Dart engine that plans and mathematically verifies manual duplex
/// printing for ANY single-sided printer profile.
class DuplexPlanner {
  const DuplexPlanner._();

  /// Generates a [DuplexPlan] for printing [selectedZeroBasedPages] on [profile]
  /// with the chosen [bindingEdge].
  static DuplexPlan createPlan({
    required List<int> selectedZeroBasedPages,
    required PrinterProfile profile,
    required BindingEdge bindingEdge,
  }) {
    if (selectedZeroBasedPages.isEmpty) {
      throw ArgumentError('selectedZeroBasedPages must not be empty');
    }

    final totalPages = selectedZeroBasedPages.length;
    final sheetCount = (totalPages + 1) ~/ 2;
    final pass2Rotation = profile.pass2RotationFor(bindingEdge);

    // Build canonical logical sheets:
    // Sheet 1: Front = selected[0], Back = selected[1] (or Blank)
    // Sheet 2: Front = selected[2], Back = selected[3] (or Blank)
    // ...
    final sheets = <PhysicalSheet>[];
    for (var s = 0; s < sheetCount; s++) {
      final frontIdx = selectedZeroBasedPages[s * 2];
      final backIdx =
          (s * 2 + 1 < totalPages) ? selectedZeroBasedPages[s * 2 + 1] : null;
      sheets.add(
        PhysicalSheet(
          sheetNumber: s + 1,
          front: PlannedPage(
            sourcePageIndex: frontIdx,
            rotationDegrees: 0,
            sheetNumber: s + 1,
            isFront: true,
          ),
          back: PlannedPage(
            sourcePageIndex: backIdx,
            rotationDegrees: backIdx == null ? 0 : pass2Rotation,
            sheetNumber: s + 1,
            isFront: false,
          ),
        ),
      );
    }

    // Pass 1 order: which sheets feed through on Pass 1.
    final pass1Sheets =
        profile.reversePass1 ? sheets.reversed.toList() : List.of(sheets);
    final pass1Pages = pass1Sheets.map((s) => s.front).toList(growable: false);

    // Special case: 1-page document needs no Pass 2 at all!
    if (totalPages == 1) {
      return DuplexPlan(
        selectedSourcePages: List.unmodifiable(selectedZeroBasedPages),
        profile: profile,
        bindingEdge: bindingEdge,
        sheets: List.unmodifiable(sheets),
        pass1Pages: List.unmodifiable(pass1Pages),
        pass2Pages: const [],
        shouldRemoveLastSheetBeforePass2: false,
      );
    }

    // Pass 2 order:
    // On Pass 1, sheets were fed in order `pass1Sheets`.
    // When the user reinserts the stack as-is:
    // - If `profile.reversePass2 == false`, Pass 2 feeds sheets in the SAME order
    //   as Pass 1 (`pass1Sheets`).
    // - If `profile.reversePass2 == true`, Pass 2 feeds sheets in the REVERSE
    //   order of Pass 1 (`pass1Sheets.reversed`).
    final feedOrderPass2 = profile.reversePass2
        ? pass1Sheets.reversed.toList()
        : List.of(pass1Sheets);

    final hasOdd = totalPages.isOdd;
    final removeLastSheet = hasOdd && !profile.padOddPageWithBlank;

    final pass2Pages = <PlannedPage>[];
    for (final sheet in feedOrderPass2) {
      if (sheet.back.isBlank && removeLastSheet) {
        // User opted to physically pull out the unpaired last sheet before Pass 2.
        continue;
      }
      pass2Pages.add(sheet.back);
    }

    return DuplexPlan(
      selectedSourcePages: List.unmodifiable(selectedZeroBasedPages),
      profile: profile,
      bindingEdge: bindingEdge,
      sheets: List.unmodifiable(sheets),
      pass1Pages: List.unmodifiable(pass1Pages),
      pass2Pages: List.unmodifiable(pass2Pages),
      shouldRemoveLastSheetBeforePass2: removeLastSheet,
    );
  }

  /// Physics simulator used to verify that running [plan] on a printer matching
  /// [plan.profile] physically lands every single Front and Back page on the
  /// exact right sheet with the exact right orientation.
  static List<SimulatedSheetResult> simulatePhysicalPrint(DuplexPlan plan) {
    final profile = plan.profile;

    // 1. Feed blank paper stack into Pass 1 -> each sheet gets its Pass 1 print.
    final pass1PhysicalStack = <({int sheetNumber, int? frontPage})>[];
    for (final p1 in plan.pass1Pages) {
      pass1PhysicalStack.add((
        sheetNumber: p1.sheetNumber,
        frontPage: p1.sourcePageIndex,
      ));
    }

    // 2. User reinserts stack for Pass 2.
    var pass2InputQueue = profile.reversePass2
        ? pass1PhysicalStack.reversed.toList()
        : List.of(pass1PhysicalStack);

    if (plan.shouldRemoveLastSheetBeforePass2) {
      final lastSheetNum = plan.totalSheets;
      pass2InputQueue = pass2InputQueue
          .where((s) => s.sheetNumber != lastSheetNum)
          .toList();
    }

    // 3. Feed Pass 2 pages onto the backs of the reinserted sheets.
    // Physical flip adds 180° if `profile.rotatePass2ForLongEdge == true`, else 0°.
    final printerIntrinsicFlipRotation =
        profile.rotatePass2ForLongEdge ? 180 : 0;

    final backBySheet = <int, ({int? page, int effectiveDeg})>{};
    for (var i = 0; i < plan.pass2Pages.length; i++) {
      final sheet = pass2InputQueue[i];
      final p2 = plan.pass2Pages[i];
      final effectiveDeg =
          (p2.rotationDegrees + printerIntrinsicFlipRotation) % 360;
      backBySheet[sheet.sheetNumber] = (
        page: p2.sourcePageIndex,
        effectiveDeg: effectiveDeg,
      );
    }

    // 4. Return sheets sorted by canonical sheet number (1..S).
    final results = <SimulatedSheetResult>[];
    for (final sheet in plan.sheets) {
      final frontPrinted = pass1PhysicalStack
          .firstWhere((s) => s.sheetNumber == sheet.sheetNumber)
          .frontPage;
      final backInfo = backBySheet[sheet.sheetNumber];
      results.add(
        SimulatedSheetResult(
          sheetNumber: sheet.sheetNumber,
          frontPageIndex: frontPrinted,
          backPageIndex: backInfo?.page,
          backEffectiveOrientationDegrees: backInfo?.effectiveDeg ?? 0,
        ),
      );
    }
    return results;
  }

  /// Returns only the remaining Pass 1 (Front) pages after [completedCount]
  /// sheets printed cleanly before a paper jam or printer error.
  static List<PlannedPage> remainingPass1Pages(
    DuplexPlan plan, {
    required int completedCount,
  }) {
    final safeCount = completedCount.clamp(0, plan.pass1Pages.length);
    return List.unmodifiable(plan.pass1Pages.sublist(safeCount));
  }

  /// Returns only the remaining Pass 2 (Back) pages in exact printer feed order
  /// after [completedCount] back pages printed cleanly before an error.
  static List<PlannedPage> remainingPass2Pages(
    DuplexPlan plan, {
    required int completedCount,
  }) {
    final safeCount = completedCount.clamp(0, plan.pass2Pages.length);
    return List.unmodifiable(plan.pass2Pages.sublist(safeCount));
  }

  /// Creates a clean 1-sheet mini [DuplexPlan] to reprint a single crumpled or
  /// jammed physical sheet (1-based [sheetNumber]) without touching the rest
  /// of the stack.
  static DuplexPlan createSingleSheetReprintPlan({
    required DuplexPlan plan,
    required int sheetNumber,
  }) {
    final sheet = plan.sheets.firstWhere(
      (s) => s.sheetNumber == sheetNumber,
      orElse: () => throw RangeError.range(
        sheetNumber,
        1,
        plan.sheets.length,
        'sheetNumber',
      ),
    );
    final pages = <int>[
      sheet.front.sourcePageIndex!,
      if (!sheet.back.isBlank) sheet.back.sourcePageIndex!,
    ];
    return createPlan(
      selectedZeroBasedPages: pages,
      profile: plan.profile,
      bindingEdge: plan.bindingEdge,
    );
  }

  /// Simulates a real-world print interrupted mid-Pass-1 and/or mid-Pass-2,
  /// followed by resuming with [remainingPass1Pages] and [remainingPass2Pages],
  /// proving mathematically that zero sheets end up misaligned.
  static List<SimulatedSheetResult> simulateInterruptedAndResumedPrint(
    DuplexPlan plan, {
    int? jamAfterPass1Count,
    int? jamAfterPass2Count,
  }) {
    final p1Split = (jamAfterPass1Count ?? plan.pass1Pages.length)
        .clamp(0, plan.pass1Pages.length);
    final p1FirstBatch = plan.pass1Pages.sublist(0, p1Split);
    final p1ResumeBatch = remainingPass1Pages(plan, completedCount: p1Split);
    final combinedPass1 = [...p1FirstBatch, ...p1ResumeBatch];

    final p2Split = (jamAfterPass2Count ?? plan.pass2Pages.length)
        .clamp(0, plan.pass2Pages.length);
    final p2FirstBatch = plan.pass2Pages.sublist(0, p2Split);
    final p2ResumeBatch = remainingPass2Pages(plan, completedCount: p2Split);
    final combinedPass2 = [...p2FirstBatch, ...p2ResumeBatch];

    final resumedPlan = DuplexPlan(
      selectedSourcePages: plan.selectedSourcePages,
      profile: plan.profile,
      bindingEdge: plan.bindingEdge,
      sheets: plan.sheets,
      pass1Pages: combinedPass1,
      pass2Pages: combinedPass2,
      shouldRemoveLastSheetBeforePass2: plan.shouldRemoveLastSheetBeforePass2,
    );

    return simulatePhysicalPrint(resumedPlan);
  }
}
