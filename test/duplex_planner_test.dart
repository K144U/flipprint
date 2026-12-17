import 'package:flipprint/core/engine/calibration_pdf_generator.dart';
import 'package:flipprint/core/engine/duplex_planner.dart';
import 'package:flipprint/core/models/printer_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DuplexPlanner exhaustive physical alignment verification', () {
    // Test EVERY combination of printer kinematics across page counts 1..15
    // and both Long-Edge and Short-Edge binding!
    final boolChoices = [false, true];

    for (final reversePass1 in boolChoices) {
      for (final reversePass2 in boolChoices) {
        for (final rotateLong in boolChoices) {
          for (final padOdd in boolChoices) {
            for (final binding in BindingEdge.values) {
              test(
                'physically aligns all pages 1..15 '
                '(rev1=$reversePass1, rev2=$reversePass2, '
                'rotLong=$rotateLong, padOdd=$padOdd, binding=${binding.name})',
                () {
                  final profile = PrinterProfile(
                    id: 'test',
                    name: 'Test Printer',
                    description: 'Synthetic kinematics profile',
                    reversePass1: reversePass1,
                    reversePass2: reversePass2,
                    rotatePass2ForLongEdge: rotateLong,
                    padOddPageWithBlank: padOdd,
                    reinsertHeadline: 'Flip',
                    reinsertSteps: const ['Flip'],
                  );

                  final expectedBackOrientation =
                      binding == BindingEdge.longEdge ? 0 : 180;

                  for (var pageCount = 1; pageCount <= 15; pageCount++) {
                    final pages = List<int>.generate(pageCount, (i) => i);
                    final plan = DuplexPlanner.createPlan(
                      selectedZeroBasedPages: pages,
                      profile: profile,
                      bindingEdge: binding,
                    );

                    final simulated = DuplexPlanner.simulatePhysicalPrint(plan);
                    expect(simulated.length, equals((pageCount + 1) ~/ 2));

                    for (var s = 0; s < simulated.length; s++) {
                      final sheet = simulated[s];
                      final expectedFront = s * 2;
                      final expectedBack =
                          (s * 2 + 1 < pageCount) ? s * 2 + 1 : null;

                      expect(
                        sheet.frontPageIndex,
                        equals(expectedFront),
                        reason: 'Sheet ${s + 1} front mismatch for N=$pageCount',
                      );
                      expect(
                        sheet.backPageIndex,
                        equals(expectedBack),
                        reason: 'Sheet ${s + 1} back mismatch for N=$pageCount',
                      );

                      if (expectedBack != null) {
                        expect(
                          sheet.backEffectiveOrientationDegrees,
                          equals(expectedBackOrientation),
                          reason:
                              'Sheet ${s + 1} back rotation mismatch for N=$pageCount',
                        );
                      }
                    }
                  }
                },
              );
            }
          }
        }
      }
    }
  });

  group('Concrete real-world printer scenarios', () {
    test('5-page PDF on Standard Inkjet (Face-Up) pads leading Blank on Pass 2',
        () {
      final inkjet = PrinterProfile.defaultPresets[0]; // reversePass2 = true
      final plan = DuplexPlanner.createPlan(
        selectedZeroBasedPages: [0, 1, 2, 3, 4],
        profile: inkjet,
        bindingEdge: BindingEdge.longEdge,
      );

      expect(plan.pass1SequenceSummary, equals('1, 3, 5'));
      expect(plan.pass2SequenceSummary, equals('Blank, 4, 2'));
      expect(plan.totalSheets, equals(3));
      expect(plan.sheetsSaved, equals(2));
      expect(plan.shouldRemoveLastSheetBeforePass2, isFalse);
    });

    test('5-page PDF on Standard Laser (Face-Down) pads trailing Blank on Pass 2',
        () {
      final laser = PrinterProfile.defaultPresets[1]; // reversePass2 = false
      final plan = DuplexPlanner.createPlan(
        selectedZeroBasedPages: [0, 1, 2, 3, 4],
        profile: laser,
        bindingEdge: BindingEdge.longEdge,
      );

      expect(plan.pass1SequenceSummary, equals('1, 3, 5'));
      expect(plan.pass2SequenceSummary, equals('2, 4, Blank'));
      expect(plan.totalSheets, equals(3));
      expect(plan.sheetsSaved, equals(2));
    });

    test('Single-page PDF requires no Pass 2', () {
      final inkjet = PrinterProfile.defaultPresets[0];
      final plan = DuplexPlanner.createPlan(
        selectedZeroBasedPages: [0],
        profile: inkjet,
        bindingEdge: BindingEdge.longEdge,
      );

      expect(plan.isSinglePage, isTrue);
      expect(plan.needsPass2, isFalse);
      expect(plan.pass1SequenceSummary, equals('1'));
      expect(plan.pass2Pages, isEmpty);
    });

    test('Custom non-contiguous page subset preserves selected page indices', () {
      final laser = PrinterProfile.defaultPresets[1];
      // User asked for pages "2, 5, 7, 9" -> 0-based [1, 4, 6, 8]
      final plan = DuplexPlanner.createPlan(
        selectedZeroBasedPages: [1, 4, 6, 8],
        profile: laser,
        bindingEdge: BindingEdge.shortEdge,
      );

      expect(plan.pass1SequenceSummary, equals('2, 7'));
      expect(plan.pass2SequenceSummary, equals('5, 9'));
      expect(plan.pass2RotationDegrees, equals(180));
    });

    test('Calibration wizard factory produces exact profile settings', () {
      final profile = PrinterProfile.fromCalibration(
        id: 'cal_1',
        name: 'Home HP DeskJet',
        letterOnBackOfSheet1IsY: true,
        arrowOnBackPointsDown: true,
      );

      expect(profile.isCalibrated, isTrue);
      expect(profile.reversePass1, isFalse);
      expect(profile.reversePass2, isTrue);
      expect(profile.rotatePass2ForLongEdge, isTrue);
      expect(profile.pass2RotationFor(BindingEdge.longEdge), equals(180));
      expect(profile.pass2RotationFor(BindingEdge.shortEdge), equals(0));
    });
  });

  group('CalibrationPdfGenerator', () {
    test('generates valid non-empty PDF bytes for Pass 1 and Pass 2', () async {
      final p1 = await CalibrationPdfGenerator.buildPass1Pdf();
      final p2 = await CalibrationPdfGenerator.buildPass2Pdf();

      // Check PDF magic header "%PDF-"
      expect(String.fromCharCodes(p1.sublist(0, 5)), equals('%PDF-'));
      expect(String.fromCharCodes(p2.sublist(0, 5)), equals('%PDF-'));
      expect(p1.length, greaterThan(500));
      expect(p2.length, greaterThan(500));
    });
  });
}
