import 'package:discipline_mind/controller/credits_controller.dart';
import 'package:discipline_mind/ui/credits/widgets/payment_success_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget dialog({bool reduced = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: PaymentSuccessDialog(
        result: PurchaseResult.success(
          creditsAdded: 500,
          previousBalance: 800,
          newBalance: 1300,
          amountPaid: 100,
        ),
      ),
    ),
  );

  testWidgets('counts up once and exposes the final balance throughout', (
    tester,
  ) async {
    await tester.pumpWidget(dialog());
    expect(find.text('800 Credits'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 810));
    expect(find.text('800 Credits'), findsNothing);
    expect(find.text('1,300 Credits'), findsNothing);
    expect(find.bySemanticsLabel('1,300 Credits'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('1,300 Credits'), findsOneWidget);
    await tester.pumpWidget(dialog());
    expect(find.text('1,300 Credits'), findsOneWidget);
  });

  testWidgets('reduced motion starts at the confirmed balance', (tester) async {
    await tester.pumpWidget(dialog(reduced: true));
    expect(find.text('1,300 Credits'), findsOneWidget);
    expect(find.text('Payment successful'), findsOneWidget);
    expect(find.text('+500 AI Credits'), findsOneWidget);
    expect(find.text('\u20B9100'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('shows exact paise and stays usable on a small screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPaymentSuccessDialog(
                context: context,
                result: PurchaseResult.success(
                  creditsAdded: 50000,
                  previousBalance: 999999,
                  newBalance: 1049999,
                  amountPaid: 100,
                  amountPaidPaise: 9999,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('\u20B999.99'), findsOneWidget);
    expect(find.text('1,049,999 Credits'), findsOneWidget);
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(PaymentSuccessDialog), findsNothing);
  });
}
