import 'package:flipprint/core/engine/duplex_planner.dart';
import 'package:flipprint/core/models/print_checkpoint.dart';
import 'package:flipprint/core/models/printer_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Mid-pass Jam Recovery & Checkpoint Simulation', () {
    for (final preset in PrinterProfile.defaultPresets) {
      for (final binding in BindingEdge.values) {
        test(
          'recovering from ANY mid-Pass-1 or mid-Pass-2 jam produces exact alignment '
          '(${preset.name}, ${binding.name})',
          () {
            final expectedOrientation =
                binding == BindingEdge.longEdge ? 0 : 180;

            for (final pageCount in [2, 5, 6, 9, 10]) {
              final pages = List<int>.generate(pageCount, (i) => i);
              final plan = DuplexPlanner.createPlan(
                selectedZeroBasedPages: pages,
                profile: preset,
                bindingEdge: binding,
              );

              for (var j1 = 0; j1 <= plan.pass1Pages.length; j1++) {
                for (var j2 = 0; j2 <= plan.pass2Pages.length; j2++) {
                  final simulated =
                      DuplexPlanner.simulateInterruptedAndResumedPrint(
                    plan,
                    jamAfterPass1Count: j1,
                    jamAfterPass2Count: j2,
                  );

                  expect(simulated.length, equals(plan.totalSheets));
                  for (var s = 0; s < simulated.length; s++) {
                    final expectedFront = s * 2;
                    final expectedBack =
                        (s * 2 + 1 < pageCount) ? s * 2 + 1 : null;
                    expect(simulated[s].frontPageIndex, equals(expectedFront));
                    expect(simulated[s].backPageIndex, equals(expectedBack));
                    if (expectedBack != null) {
                      expect(
                        simulated[s].backEffectiveOrientationDegrees,
                        equals(expectedOrientation),
                      );
                    }
                  }
                }
              }
            }
          },
        );
      }
    }

    test('Single damaged sheet reprint isolates exact Front & Back pages', () {
      final inkjet = PrinterProfile.defaultPresets[0];
      final plan = DuplexPlanner.createPlan(
        selectedZeroBasedPages: [0, 1, 2, 3, 4, 5, 6],
        profile: inkjet,
        bindingEdge: BindingEdge.longEdge,
      );

      // Sheet 3 has Front=Page 5 (idx 4), Back=Page 6 (idx 5)
      final sheet3Plan = DuplexPlanner.createSingleSheetReprintPlan(
        plan: plan,
        sheetNumber: 3,
      );
      expect(sheet3Plan.totalSheets, equals(1));
      expect(sheet3Plan.pass1SequenceSummary, equals('5'));
      expect(sheet3Plan.pass2SequenceSummary, equals('6'));

      // Sheet 4 (last odd sheet) has Front=Page 7 (idx 6), Back=Blank -> 1-pass only!
      final sheet4Plan = DuplexPlanner.createSingleSheetReprintPlan(
        plan: plan,
        sheetNumber: 4,
      );
      expect(sheet4Plan.isSinglePage, isTrue);
      expect(sheet4Plan.needsPass2, isFalse);
      expect(sheet4Plan.pass1SequenceSummary, equals('7'));
    });

    test('PrintCheckpoint serializes and restores cleanly', () {
      final cp = PrintCheckpoint(
        jobId: 'job_123',
        pdfPath: '/app/active_job/active_document.pdf',
        displayName: 'Notes.pdf',
        totalDocumentPages: 12,
        profileId: 'preset_inkjet_face_up',
        bindingEdge: BindingEdge.shortEdge,
        pageRangeInput: '1-9',
        selectedZeroBasedPages: [0, 1, 2, 3, 4, 5, 6, 7, 8],
        stage: CheckpointStage.pass2Interrupted,
        pass1CompletedCount: 5,
        pass2CompletedCount: 2,
        updatedAt: DateTime(2026, 12, 17, 9, 0),
      );

      final restored = PrintCheckpoint.tryDecode(cp.encode());
      expect(restored, isNotNull);
      expect(restored!.jobId, equals(cp.jobId));
      expect(restored.displayName, equals('Notes.pdf'));
      expect(restored.bindingEdge, equals(BindingEdge.shortEdge));
      expect(restored.stage, equals(CheckpointStage.pass2Interrupted));
      expect(restored.pass1CompletedCount, equals(5));
      expect(restored.pass2CompletedCount, equals(2));
      expect(restored.selectedZeroBasedPages, equals(cp.selectedZeroBasedPages));
      expect(restored.isResumable, isTrue);
    });
  });
}
