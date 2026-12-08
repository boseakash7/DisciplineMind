import 'package:discipline_mind/controller/analyst_subscription_controller.dart';
import 'package:discipline_mind/ui/main_home/trade_process.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'support/analyst_step_actions.dart';
import 'support/fake_analyst_service.dart';

const String _userId = '1';

/// Registers the analyst controller against the fake endpoints before the
/// setup screen can create a network-backed one.
void useFakeAnalystEndpoints() {
  Get.put(
    AnalystSubscriptionController(
      userId: _userId,
      service: FakeAnalystService(),
    ),
    tag: _userId,
  );
  addTearDown(
    () => Get.delete<AnalystSubscriptionController>(tag: _userId, force: true),
  );
}

void main() {
  testWidgets('Setup branches preserve capital and custom rules', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    useFakeAnalystEndpoints();
    await tester.pumpWidget(
      const MaterialApp(
        home: TradingProcessScreen(userId: _userId, skipWelcome: true),
      ),
    );
    Future<void> next() async {
      await tester.ensureVisible(find.text('Next'));
      await tester.tap(find.text('Next').hitTestable());
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Options'));
    await next();
    await tester.tap(find.text('Nifty 50'));
    await next();
    expect(find.text('Step 3 of 7'), findsNothing);
    expect(find.text('Step 3 of 8'), findsOneWidget);
    expect(find.textContaining('Coming Soon'), findsNothing);
    await next();

    // Step 4 — an analyst subscription is required before the flow moves on.
    expect(find.text('Step 4 of 8'), findsOneWidget);
    await completeAnalystSubscription(tester);

    expect(find.text('Step 5 of 8'), findsOneWidget);
    expect(find.text('Risk Management'), findsOneWidget);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '20000');
    await tester.pump();
    expect(find.text('\u20b9400'), findsOneWidget);
    await next();
    expect(find.text('Step 6 of 8'), findsOneWidget);

    // Broker -> Capital -> Analyst -> Setup selection.
    for (var back = 0; back < 3; back++) {
      await tester.tap(
        find.byIcon(Icons.arrow_back_ios_new_rounded).hitTestable(),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Create My Own Setup'));
    await next();

    // The analyst step is already satisfied: the subscribed analyst opens
    // its profile, where Next passes straight through.
    expect(find.text('Step 4 of 8'), findsOneWidget);
    await tapAndSettle(tester, find.text('Pro Trader Analysis'));
    await next();

    expect(find.text('Trading Capital & Rules'), findsOneWidget);
    expect(find.text('Risk Management'), findsNothing);
    expect(find.text('20,000'), findsOneWidget);
  });
  testWidgets('Usage permission actions stay visible while content scrolls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    useFakeAnalystEndpoints();
    await tester.pumpWidget(
      const MaterialApp(
        home: TradingProcessScreen(userId: _userId, skipWelcome: true),
      ),
    );
    final pages = tester.widget<PageView>(find.byType(PageView));
    pages.controller!.jumpToPage(8);
    await tester.pumpAndSettle();
    final button = find.text('Enable Permission').hitTestable();
    expect(button, findsOneWidget);
    expect(find.text('Not Now').hitTestable(), findsOneWidget);
    final before = tester.getCenter(button);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(button), before);
  });
}
