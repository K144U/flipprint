import '../models/printer_profile.dart';
import 'duplex_planner.dart';

/// Page layout mode applied before splitting into Front (Pass 1) & Back (Pass 2).
enum ImpositionMode {
  /// Standard 1 PDF page per side (2 pages per physical sheet — 50% paper saved).
  normal,

  /// 2 PDF pages side-by-side per landscape side (4 pages per sheet — 75% paper saved).
  twoUp,

  /// Saddle-stitch folded booklet: fold stack in half to read like a real book!
  booklet,
}

extension ImpositionModeLabel on ImpositionMode {
  String get shortLabel => switch (this) {
        ImpositionMode.normal => '1-Up',
        ImpositionMode.twoUp => '2-Up (4/sheet)',
        ImpositionMode.booklet => 'Booklet',
      };

  String get title => switch (this) {
        ImpositionMode.normal => 'Normal (1 page per side)',
        ImpositionMode.twoUp => '2-Up (2 pages per side)',
        ImpositionMode.booklet => 'Folded Booklet (Saddle-Stitch)',
      };

  String get subtitle => switch (this) {
        ImpositionMode.normal => 'Standard double-sided printing (saves 50% paper)',
        ImpositionMode.twoUp => '4 PDF pages per physical sheet (saves 75% paper)',
        ImpositionMode.booklet => 'Fold the printed stack in half like a real booklet',
      };
}

/// One physical side of paper in an imposed pass (either 1 full page or
/// Left + Right pages side-by-side for 2-Up / Booklet).
class ImposedSide {
  const ImposedSide({
    required this.leftSourceIndex,
    this.rightSourceIndex,
    required this.isTwoPageSide,
    required this.rotationDegrees,
    required this.sheetNumber,
    required this.isFront,
    this.drawFoldMarks = false,
  });

  /// For 1-Up: the single source page (or `null` for Blank).
  /// For 2-Up / Booklet: the Left half page (or `null` for Blank half).
  final int? leftSourceIndex;

  /// For 2-Up / Booklet: the Right half page (or `null` for Blank half).
  final int? rightSourceIndex;

  final bool isTwoPageSide;
  final int rotationDegrees;
  final int sheetNumber;
  final bool isFront;
  final bool drawFoldMarks;

  bool get isCompletelyBlank =>
      leftSourceIndex == null && (!isTwoPageSide || rightSourceIndex == null);

  String get displayLabel {
    if (!isTwoPageSide) {
      return leftSourceIndex == null ? 'Blank' : 'Page ${leftSourceIndex! + 1}';
    }
    final l = leftSourceIndex == null ? '—' : '${leftSourceIndex! + 1}';
    final r = rightSourceIndex == null ? '—' : '${rightSourceIndex! + 1}';
    if (leftSourceIndex == null && rightSourceIndex == null) return 'Blank';
    return '$l | $r';
  }

  Map<String, dynamic> toNativeMap() => {
        'leftSourceIndex': leftSourceIndex,
        'rightSourceIndex': rightSourceIndex,
        'isTwoPageSide': isTwoPageSide,
        'rotation': rotationDegrees,
        'drawFoldMarks': drawFoldMarks,
      };
}

class ImposedSheet {
  const ImposedSheet({
    required this.sheetNumber,
    required this.front,
    required this.back,
  });

  final int sheetNumber;
  final ImposedSide front;
  final ImposedSide back;
}

/// Complete imposed 2-pass plan supporting Normal, 2-Up, and Saddle-Stitch Booklet!
class ImposedDuplexPlan {
  const ImposedDuplexPlan({
    required this.mode,
    required this.selectedSourcePages,
    required this.profile,
    required this.bindingEdge,
    required this.sheets,
    required this.pass1Sides,
    required this.pass2Sides,
    required this.shouldRemoveLastSheetBeforePass2,
    required this.expectedFirstFeedFrontLabel,
  });

  final ImpositionMode mode;
  final List<int> selectedSourcePages;
  final PrinterProfile profile;
  final BindingEdge bindingEdge;
  final List<ImposedSheet> sheets;
  final List<ImposedSide> pass1Sides;
  final List<ImposedSide> pass2Sides;
  final bool shouldRemoveLastSheetBeforePass2;

  /// Top-Sheet Sanity Guard: exact front label expected to feed FIRST on Pass 2!
  final String expectedFirstFeedFrontLabel;

  int get totalSelectedPages => selectedSourcePages.length;
  int get totalSheets => sheets.length;
  bool get needsPass2 => pass2Sides.isNotEmpty;
  bool get isSinglePassOnly => !needsPass2;
  bool get hasBlankBackSheet => sheets.any((s) => s.back.isCompletelyBlank);
  int get pass2RotationDegrees =>
      pass2Sides.where((s) => !s.isCompletelyBlank).firstOrNull?.rotationDegrees ??
      0;

  int get sheetsSaved =>
      totalSelectedPages > totalSheets ? totalSelectedPages - totalSheets : 0;

  String get pass1SequenceSummary =>
      pass1Sides.map((s) => s.displayLabel).join(', ');

  String get pass2SequenceSummary =>
      pass2Sides.map((s) => s.displayLabel).join(', ');
}

/// One safe chunk inside [BatchedPrintJob] when printing large PDFs in batches.
class PrintBatch {
  const PrintBatch({
    required this.batchIndex,
    required this.totalBatches,
    required this.selectedSourcePages,
    required this.plan,
  });

  final int batchIndex; // 0-based
  final int totalBatches;
  final List<int> selectedSourcePages;
  final ImposedDuplexPlan plan;

  int get batchNumber => batchIndex + 1;
  String get pageSpanLabel {
    if (selectedSourcePages.isEmpty) return '';
    final first = selectedSourcePages.first + 1;
    final last = selectedSourcePages.last + 1;
    return first == last ? 'Page $first' : 'Pages $first–$last';
  }
}

/// Pure-Dart planner supporting Normal 1-Up, 2-Up (4 pages/sheet), Saddle-Stitch
/// Folded Booklets, Safe Batch Chunking, Top-Sheet Guard, and Jam Recovery.
class ImpositionPlanner {
  const ImpositionPlanner._();

  static ImposedDuplexPlan createPlan({
    required List<int> selectedZeroBasedPages,
    required PrinterProfile profile,
    required BindingEdge bindingEdge,
    required ImpositionMode mode,
  }) {
    if (selectedZeroBasedPages.isEmpty) {
      throw ArgumentError('selectedZeroBasedPages must not be empty');
    }

    // For landscape 2-Up & Booklet sheets flipped along the spine (short edge of
    // portrait paper = center fold of landscape sheet!), when printed in
    // landscape on a portrait-fed printer, booklet spine aligns with the short
    // edge of the physical portrait paper.
    final effectiveBinding =
        mode == ImpositionMode.booklet ? BindingEdge.shortEdge : bindingEdge;
    final pass2Rot = profile.pass2RotationFor(effectiveBinding);

    final sheets = switch (mode) {
      ImpositionMode.normal => _buildNormalSheets(
          selectedZeroBasedPages,
          pass2Rot,
        ),
      ImpositionMode.twoUp => _buildTwoUpSheets(
          selectedZeroBasedPages,
          pass2Rot,
        ),
      ImpositionMode.booklet => _buildBookletSheets(
          selectedZeroBasedPages,
          pass2Rot,
        ),
    };

    final pass1Sheets =
        profile.reversePass1 ? sheets.reversed.toList() : List.of(sheets);
    final pass1Sides = pass1Sheets.map((s) => s.front).toList(growable: false);

    // If every single back side is completely blank (e.g. 1-page Normal or 1-2 page 2-Up),
    // no Pass 2 is needed at all!
    final allBacksBlank = sheets.every((s) => s.back.isCompletelyBlank);
    if (allBacksBlank) {
      return ImposedDuplexPlan(
        mode: mode,
        selectedSourcePages: List.unmodifiable(selectedZeroBasedPages),
        profile: profile,
        bindingEdge: effectiveBinding,
        sheets: List.unmodifiable(sheets),
        pass1Sides: List.unmodifiable(pass1Sides),
        pass2Sides: const [],
        shouldRemoveLastSheetBeforePass2: false,
        expectedFirstFeedFrontLabel: pass1Sides.first.displayLabel,
      );
    }

    final feedOrderPass2 = profile.reversePass2
        ? pass1Sheets.reversed.toList()
        : List.of(pass1Sheets);

    final hasTrailingBlankBack = sheets.last.back.isCompletelyBlank;
    final removeLastSheet =
        hasTrailingBlankBack && !profile.padOddPageWithBlank;

    final pass2Sides = <ImposedSide>[];
    ImposedSheet? firstFedSheetPass2;
    for (final sheet in feedOrderPass2) {
      if (sheet.back.isCompletelyBlank && removeLastSheet) {
        continue;
      }
      firstFedSheetPass2 ??= sheet;
      pass2Sides.add(sheet.back);
    }

    return ImposedDuplexPlan(
      mode: mode,
      selectedSourcePages: List.unmodifiable(selectedZeroBasedPages),
      profile: profile,
      bindingEdge: effectiveBinding,
      sheets: List.unmodifiable(sheets),
      pass1Sides: List.unmodifiable(pass1Sides),
      pass2Sides: List.unmodifiable(pass2Sides),
      shouldRemoveLastSheetBeforePass2: removeLastSheet,
      expectedFirstFeedFrontLabel:
          firstFedSheetPass2?.front.displayLabel ?? pass1Sides.first.displayLabel,
    );
  }

  /// Chunks a large document into safe batches of at most [maxSheetsPerBatch]
  /// physical sheets per batch. Pass `null` or `0` for all-at-once.
  ///
  /// Note: Saddle-Stitch Booklets cannot be split mid-signature, so booklet mode
  /// always prints as 1 complete signature batch.
  static List<PrintBatch> createBatches({
    required List<int> selectedZeroBasedPages,
    required PrinterProfile profile,
    required BindingEdge bindingEdge,
    required ImpositionMode mode,
    int? maxSheetsPerBatch,
  }) {
    if (selectedZeroBasedPages.isEmpty) {
      throw ArgumentError('selectedZeroBasedPages must not be empty');
    }

    if (mode == ImpositionMode.booklet ||
        maxSheetsPerBatch == null ||
        maxSheetsPerBatch <= 0) {
      final plan = createPlan(
        selectedZeroBasedPages: selectedZeroBasedPages,
        profile: profile,
        bindingEdge: bindingEdge,
        mode: mode,
      );
      return [
        PrintBatch(
          batchIndex: 0,
          totalBatches: 1,
          selectedSourcePages: List.unmodifiable(selectedZeroBasedPages),
          plan: plan,
        ),
      ];
    }

    final pagesPerSheet = mode == ImpositionMode.twoUp ? 4 : 2;
    final pagesPerBatch = maxSheetsPerBatch * pagesPerSheet;

    final chunks = <List<int>>[];
    for (var i = 0; i < selectedZeroBasedPages.length; i += pagesPerBatch) {
      final end = (i + pagesPerBatch).clamp(0, selectedZeroBasedPages.length);
      chunks.add(selectedZeroBasedPages.sublist(i, end));
    }

    return List<PrintBatch>.generate(chunks.length, (idx) {
      final chunk = chunks[idx];
      final plan = createPlan(
        selectedZeroBasedPages: chunk,
        profile: profile,
        bindingEdge: bindingEdge,
        mode: mode,
      );
      return PrintBatch(
        batchIndex: idx,
        totalBatches: chunks.length,
        selectedSourcePages: List.unmodifiable(chunk),
        plan: plan,
      );
    });
  }

  static List<ImposedSide> remainingPass1Sides(
    ImposedDuplexPlan plan, {
    required int completedCount,
  }) {
    final safe = completedCount.clamp(0, plan.pass1Sides.length);
    return List.unmodifiable(plan.pass1Sides.sublist(safe));
  }

  static List<ImposedSide> remainingPass2Sides(
    ImposedDuplexPlan plan, {
    required int completedCount,
  }) {
    final safe = completedCount.clamp(0, plan.pass2Sides.length);
    return List.unmodifiable(plan.pass2Sides.sublist(safe));
  }

  /// Creates a 1-sheet reprint plan for a single damaged sheet from [plan].
  static ImposedDuplexPlan createSingleSheetReprintPlan({
    required ImposedDuplexPlan plan,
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
    final singleSheet = ImposedSheet(
      sheetNumber: 1,
      front: sheet.front,
      back: sheet.back,
    );
    return ImposedDuplexPlan(
      mode: plan.mode,
      selectedSourcePages: [
        if (sheet.front.leftSourceIndex != null) sheet.front.leftSourceIndex!,
        if (sheet.front.rightSourceIndex != null) sheet.front.rightSourceIndex!,
        if (sheet.back.leftSourceIndex != null) sheet.back.leftSourceIndex!,
        if (sheet.back.rightSourceIndex != null) sheet.back.rightSourceIndex!,
      ],
      profile: plan.profile,
      bindingEdge: plan.bindingEdge,
      sheets: [singleSheet],
      pass1Sides: [sheet.front],
      pass2Sides: sheet.back.isCompletelyBlank ? const [] : [sheet.back],
      shouldRemoveLastSheetBeforePass2: false,
      expectedFirstFeedFrontLabel: sheet.front.displayLabel,
    );
  }

  /// Converts a 1-Up [ImposedDuplexPlan] back to [DuplexPlan] if needed.
  static DuplexPlan toLegacyNormalPlan(ImposedDuplexPlan plan) {
    return DuplexPlanner.createPlan(
      selectedZeroBasedPages: plan.selectedSourcePages,
      profile: plan.profile,
      bindingEdge: plan.bindingEdge,
    );
  }

  static List<ImposedSheet> _buildNormalSheets(
    List<int> pages,
    int pass2Rot,
  ) {
    final sheetCount = (pages.length + 1) ~/ 2;
    return List<ImposedSheet>.generate(sheetCount, (s) {
      final f = pages[s * 2];
      final b = (s * 2 + 1 < pages.length) ? pages[s * 2 + 1] : null;
      return ImposedSheet(
        sheetNumber: s + 1,
        front: ImposedSide(
          leftSourceIndex: f,
          isTwoPageSide: false,
          rotationDegrees: 0,
          sheetNumber: s + 1,
          isFront: true,
        ),
        back: ImposedSide(
          leftSourceIndex: b,
          isTwoPageSide: false,
          rotationDegrees: b == null ? 0 : pass2Rot,
          sheetNumber: s + 1,
          isFront: false,
        ),
      );
    });
  }

  static List<ImposedSheet> _buildTwoUpSheets(
    List<int> pages,
    int pass2Rot,
  ) {
    final sheetCount = (pages.length + 3) ~/ 4;
    return List<ImposedSheet>.generate(sheetCount, (s) {
      final base = s * 4;
      int? at(int offset) =>
          (base + offset < pages.length) ? pages[base + offset] : null;
      final bLeft = at(2);
      final bRight = at(3);
      final backBlank = bLeft == null && bRight == null;

      return ImposedSheet(
        sheetNumber: s + 1,
        front: ImposedSide(
          leftSourceIndex: at(0),
          rightSourceIndex: at(1),
          isTwoPageSide: true,
          rotationDegrees: 0,
          sheetNumber: s + 1,
          isFront: true,
        ),
        back: ImposedSide(
          leftSourceIndex: bLeft,
          rightSourceIndex: bRight,
          isTwoPageSide: true,
          rotationDegrees: backBlank ? 0 : pass2Rot,
          sheetNumber: s + 1,
          isFront: false,
        ),
      );
    });
  }

  /// Saddle-stitch booklet imposition:
  /// Pads total pages to a multiple of 4 (`M`), produces `M / 4` physical sheets:
  /// - Sheet `k` Front: `[Left = M - 1 - 2k, Right = 2k]`
  /// - Sheet `k` Back:  `[Left = 2k + 1,     Right = M - 2 - 2k]`
  static List<ImposedSheet> _buildBookletSheets(
    List<int> pages,
    int pass2Rot,
  ) {
    final paddedLen = ((pages.length + 3) ~/ 4) * 4;
    final sheetCount = paddedLen ~/ 4;
    int? pageAt(int slot) => slot < pages.length ? pages[slot] : null;

    return List<ImposedSheet>.generate(sheetCount, (k) {
      final fLeft = pageAt(paddedLen - 1 - 2 * k);
      final fRight = pageAt(2 * k);
      final bLeft = pageAt(2 * k + 1);
      final bRight = pageAt(paddedLen - 2 - 2 * k);
      final backBlank = bLeft == null && bRight == null;

      return ImposedSheet(
        sheetNumber: k + 1,
        front: ImposedSide(
          leftSourceIndex: fLeft,
          rightSourceIndex: fRight,
          isTwoPageSide: true,
          rotationDegrees: 0,
          sheetNumber: k + 1,
          isFront: true,
          drawFoldMarks: true,
        ),
        back: ImposedSide(
          leftSourceIndex: bLeft,
          rightSourceIndex: bRight,
          isTwoPageSide: true,
          rotationDegrees: backBlank ? 0 : pass2Rot,
          sheetNumber: k + 1,
          isFront: false,
          drawFoldMarks: true,
        ),
      );
    });
  }
}
