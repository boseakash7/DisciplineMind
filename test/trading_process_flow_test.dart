import 'package:discipline_mind/controller/analyst_subscription_controller.dart';
import 'package:discipline_mind/ui/main_home/trade_process.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  setUp(() {
    const channel = MethodChannel('com.discipline_mind/app_block_manager');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'installedBrokers')
            return {'com.zerodha.kite3': {}};
          return null;
        });
  });

  testWidgets(
    'Setup keeps the analyst subscription when switching to custom rules',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      useFakeAnalystEndpoints();
      await tester.pumpWidget(
        MaterialApp(
          home: TradingProcessScreen(
            userId: _userId,
            skipWelcome: true,
            instrumentService: FakeInstrumentService(),
          ),
        ),
      );
      Future<void> next() async {
        await tester.ensureVisible(find.text('Next'));
        await tester.tap(find.text('Next').hitTestable());
        await tester.pumpAndSettle();
      }

      for (final segment in ['Equity [Stocks]', 'Futures']) {
        await tapAndSettle(tester, find.text(segment));
        await next();
        expect(find.text('Select Trading Setup'), findsOneWidget);
        await tapAndSettle(
          tester,
          find.byIcon(Icons.arrow_back_ios_new_rounded),
        );
      }
      await tapAndSettle(tester, find.text('Options'));
      await next();
      expect(find.text('Options Trading'), findsOneWidget);
      await tapAndSettle(tester, find.text('Option Selling'));
      await next();
      expect(find.text('Step 3 of 7'), findsOneWidget);
      await next();
      expect(find.text('Step 4 of 7'), findsOneWidget);
      await completeAnalystSubscription(tester);
      expect(find.text('Step 5 of 7'), findsOneWidget);
      expect(find.text('Select Your Broker App'), findsOneWidget);

      for (var back = 0; back < 2; back++) {
        await tapAndSettle(
          tester,
          find.byIcon(Icons.arrow_back_ios_new_rounded),
        );
      }
      await tapAndSettle(tester, find.text('Create My Own Setup'));
      await next();
      expect(find.text('Step 4 of 8'), findsOneWidget);
      await openFeatured(tester);
      await tapAndSettle(tester, find.text('Pro Trader Analysis'));
      await next();
      expect(find.text('Trading Rules'), findsOneWidget);
      expect(find.text('Select Index'), findsNothing);
    },
  );
  testWidgets('An own setup in futures asks for the index', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    useFakeAnalystEndpoints();
    await tester.pumpWidget(
      MaterialApp(
        home: TradingProcessScreen(
          userId: _userId,
          skipWelcome: true,
          instrumentService: FakeInstrumentService(failures: 1),
        ),
      ),
    );
    await tapAndSettle(tester, find.text('Futures'));
    await tapAndSettle(tester, find.text('Next'));
    await tapAndSettle(tester, find.text('Create My Own Setup'));
    await tapAndSettle(tester, find.text('Next'));
    await completeAnalystSubscription(tester);
    expect(find.text('Select Index'), findsOneWidget);
    expect(find.text('No internet connection'), findsOneWidget);
    await tapAndSettle(tester, find.text('Try Again'));

    await tapAndSettle(tester, find.text('Next'));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Trading Rules'), findsOneWidget);

    await tapAndSettle(tester, find.text('BankNifty'));
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'BankNifty'))
          .selected,
      isTrue,
    );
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
