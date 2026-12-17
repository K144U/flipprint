import 'package:flipprint/core/engine/imposition_planner.dart';
import 'package:flipprint/core/models/printer_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ImpositionPlanner — 2-Up Mode', () {
    test('8-page PDF prints on 2 physical sheets (4 pages/sheet) saving 6 sheets',
        () {
      final inkjet = PrinterProfile.defaultPresets[0]; // reversePass2 = true
      final plan = ImpositionPlanner.createPlan(
        selectedZeroBasedPages: [0, 1, 2, 3, 4, 5, 6, 7],
        profile: inkjet,
        bindingEdge: BindingEdge.longEdge,
        mode: ImpositionMode.twoUp,
      );

      expect(plan.totalSheets, equals(2));
      expect(plan.sheetsSaved, equals(6));
      expect(plan.pass1SequenceSummary, equals('1 | 2, 5 | 6'));
      // Reverse inkjet feeds Sheet 2 first, then Sheet 1
      expect(plan.pass2SequenceSummary, equals('7 | 8, 3 | 4'));
      expect(plan.expectedFirstFeedFrontLabel, equals('5 | 6'));
    });

    test('5-page PDF on 2-Up pads Sheet 2 back with Blank cleanly', () {
      final inkjet = PrinterProfile.defaultPresets[0];
      final plan = ImpositionPlanner.createPlan(
        selectedZeroBasedPages: [0, 1, 2, 3, 4],
        profile: inkjet,
        bindingEdge: BindingEdge.longEdge,
        mode: ImpositionMode.twoUp,
      );

      expect(plan.totalSheets, equals(2));
      expect(plan.pass1SequenceSummary, equals('1 | 2, 5 | —'));
      expect(plan.pass2SequenceSummary, equals('Blank, 3 | 4'));
    });

    test('2-page PDF in 2-Up fits on 1 front side and needs no Pass 2', () {
      final laser = PrinterProfile.defaultPresets[1];
      final plan = ImpositionPlanner.createPlan(
        selectedZeroBasedPages: [0, 1],
        profile: laser,
        bindingEdge: BindingEdge.longEdge,
        mode: ImpositionMode.twoUp,
      );

      expect(plan.totalSheets, equals(1));
      expect(plan.needsPass2, isFalse);
      expect(plan.pass1SequenceSummary, equals('1 | 2'));
    });
  });

  group('ImpositionPlanner — Folded Booklet (Saddle-Stitch)', () {
    test('8-page booklet produces classic [8|1]/[2|7] and [6|3]/[4|5] sheets',
        () {
      final laser = PrinterProfile.defaultPresets[1]; // reversePass2 = false
      final plan = ImpositionPlanner.createPlan(
        selectedZeroBasedPages: [0, 1, 2, 3, 4, 5, 6, 7],
        profile: laser,
        bindingEdge: BindingEdge.longEdge,
        mode: ImpositionMode.booklet,
      );

      expect(plan.totalSheets, equals(2));
      expect(plan.sheets[0].front.displayLabel, equals('8 | 1'));
      expect(plan.sheets[0].back.displayLabel, equals('2 | 7'));
      expect(plan.sheets[1].front.displayLabel, equals('6 | 3'));
      expect(plan.sheets[1].back.displayLabel, equals('4 | 5'));
      expect(plan.pass1SequenceSummary, equals('8 | 1, 6 | 3'));
      expect(plan.pass2SequenceSummary, equals('2 | 7, 4 | 5'));
    });

    test('5-page booklet pads to 8 slots with clean trailing blanks', () {
      final laser = PrinterProfile.defaultPresets[1];
      final plan = ImpositionPlanner.createPlan(
        selectedZeroBasedPages: [0, 1, 2, 3, 4],
        profile: laser,
        bindingEdge: BindingEdge.longEdge,
        mode: ImpositionMode.booklet,
      );

      expect(plan.totalSheets, equals(2));
      expect(plan.sheets[0].front.displayLabel, equals('— | 1'));
      expect(plan.sheets[0].back.displayLabel, equals('2 | —'));
      expect(plan.sheets[1].front.displayLabel, equals('— | 3'));
      expect(plan.sheets[1].back.displayLabel, equals('4 | 5'));
    });
  });

  group('ImpositionPlanner — Safe Batch Chunking', () {
    test('chunks 50-page Normal PDF into 3 safe batches of 10 sheets (20 pages)',
        () {
      final inkjet = PrinterProfile.defaultPresets[0];
      final pages = List<int>.generate(50, (i) => i);
      final batches = ImpositionPlanner.createBatches(
        selectedZeroBasedPages: pages,
        profile: inkjet,
        bindingEdge: BindingEdge.longEdge,
        mode: ImpositionMode.normal,
        maxSheetsPerBatch: 10,
      );

      expect(batches.length, equals(3));
      expect(batches[0].pageSpanLabel, equals('Pages 1–20'));
      expect(batches[0].plan.totalSheets, equals(10));
      expect(batches[1].pageSpanLabel, equals('Pages 21–40'));
      expect(batches[1].plan.totalSheets, equals(10));
      expect(batches[2].pageSpanLabel, equals('Pages 41–50'));
      expect(batches[2].plan.totalSheets, equals(5));
    });

    test('chunks 50-page 2-Up PDF into 2 safe batches of 10 sheets (40 pages)',
        () {
      final inkjet = PrinterProfile.defaultPresets[0];
      final pages = List<int>.generate(50, (i) => i);
      final batches = ImpositionPlanner.createBatches(
        selectedZeroBasedPages: pages,
        profile: inkjet,
        bindingEdge: BindingEdge.longEdge,
        mode: ImpositionMode.twoUp,
        maxSheetsPerBatch: 10,
      );

      expect(batches.length, equals(2));
      expect(batches[0].plan.totalSheets, equals(10));
      expect(batches[1].plan.totalSheets, equals(3));
    });

    test('Top-Sheet Guard identifies exact first-feeding sheet for Laser vs Inkjet',
        () {
      final inkjet = PrinterProfile.defaultPresets[0]; // reversePass2 = true
      final laser = PrinterProfile.defaultPresets[1]; // reversePass2 = false

      final pInk = ImpositionPlanner.createPlan(
        selectedZeroBasedPages: [0, 1, 2, 3, 4],
        profile: inkjet,
        bindingEdge: BindingEdge.longEdge,
        mode: ImpositionMode.normal,
      );
      final pLas = ImpositionPlanner.createPlan(
        selectedZeroBasedPages: [0, 1, 2, 3, 4],
        profile: laser,
        bindingEdge: BindingEdge.longEdge,
        mode: ImpositionMode.normal,
      );

      expect(pInk.expectedFirstFeedFrontLabel, equals('Page 5'));
      expect(pLas.expectedFirstFeedFrontLabel, equals('Page 1'));
    });
  });
}
