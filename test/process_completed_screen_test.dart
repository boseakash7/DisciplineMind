import 'package:discipline_mind/ui/main_home/widgets/process_completed_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  for (final width in [369, 320, 412]) {
    testWidgets('completion page at width $width', (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = Size(width * 2, width == 369 ? 1600 : 1300);
      addTearDown(tester.view.resetPhysicalSize); 
      addTearDown(tester.view.resetDevicePixelRatio);
      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.white,
            body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(width == 320 ? 1.6 : 1)),
              child: Padding(
                padding: const EdgeInsets.only(top: 24),
                child: ProcessCompletedScreen(onGotIt: () => closed = true),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/new_logo_zeno_ai.jpg'),
          tester.element(find.byType(ProcessCompletedScreen)),
        ),
      );
      await tester.pumpAndSettle();
      if (width == 369) {
        // Coordinates from the 738 x 1600 reference at 2x density.
        expect(tester.getCenter(find.text('Got It')).dy, closeTo(738, 2));
        expect(tester.getTopLeft(find.text('KYC Verification')).dx, closeTo(119, 1));
      }
      expect(find.text('KYC Verification'), findsOneWidget);
      final button = find.text('Got It');
      if (width != 369) await tester.ensureVisible(button);
      await tester.tap(button);
      expect(closed, isTrue);
    });
  }
}
