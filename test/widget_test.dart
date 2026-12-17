import 'package:flipprint/main.dart';
import 'package:flipprint/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('HomeScreen renders FlipPrint hero, picker CTA, and calibration entry',
      (WidgetTester tester) async {
    final controller = FlipPrintController();
    await tester.pumpWidget(FlipPrintApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('FlipPrint'), findsOneWidget);
    expect(find.text('Select a PDF to Print'), findsOneWidget);
    expect(find.text('Calibrate My Printer (2 sheets)'), findsOneWidget);

    // Navigate into Calibration Wizard
    await tester.tap(find.text('Calibrate My Printer (2 sheets)'));
    await tester.pumpAndSettle();

    expect(find.text('2-Sheet Perfect Alignment Test'), findsOneWidget);
    expect(find.text('Start Calibration'), findsOneWidget);

    controller.dispose();
  });
}
