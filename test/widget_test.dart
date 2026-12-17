import 'package:flipprint/main.dart';
import 'package:flipprint/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('HomeScreen renders clean FlipPrint studio and opens calibration',
      (WidgetTester tester) async {
    final controller = FlipPrintController();
    await tester.pumpWidget(FlipPrintApp(controller: controller));
    // Use pump() instead of pumpAndSettle() because AnimatedPaperFlip repeats.
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('FlipPrint'), findsOneWidget);
    expect(find.text('Select a PDF to Print'), findsOneWidget);
    expect(find.text('Calibrate'), findsOneWidget);

    await tester.tap(find.text('Calibrate'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('2-Sheet Perfect Alignment'), findsOneWidget);
    expect(find.text('Start Calibration'), findsOneWidget);

    controller.dispose();
  });
}
