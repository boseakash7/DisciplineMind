import 'dart:async';

import 'package:discipline_mind/controller/analyst_subscription_controller.dart';
import 'package:discipline_mind/model/analyst_models.dart';
import 'package:discipline_mind/model/process_instrument_model.dart';
import 'package:discipline_mind/model/trading_process_model.dart';
import 'package:discipline_mind/ui/main_home/trade_process.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'support/analyst_step_actions.dart';
import 'support/fake_analyst_service.dart';

const buying = AnalystSelection(
  segment: 'options',
  optionTradeType: 'option_buying',
);
const selling = AnalystSelection(
  segment: 'options',
  optionTradeType: 'option_selling',
);

final buyer = fakeAnalyst(1, 'Buyer');
final seller = fakeAnalyst(2, 'Seller');

FakeAnalystService bySelection({List<int> subscribedTo = const []}) =>
    FakeAnalystService(
      subscribedTo: subscribedTo,
      available: (selection) async => [
        if (selection == null || selection == buying) buyer,
        if (selection == null || selection == selling) seller,
      ],
    );

Future<AnalystSubscriptionController> setupController(
  FakeAnalystService service,
) async {
  final controller = Get.put(
    AnalystSubscriptionController(
      userId: '1',
      service: service,
      subscriptionLimit: 1,
      requiresSelection: true,
    ),
    tag: '1',
  );
  addTearDown(
    () => Get.delete<AnalystSubscriptionController>(tag: '1', force: true),
  );
  await Future<void>.delayed(Duration.zero);
  return controller;
}

void main() {
  test('Selection is sent as the analysts filter', () {
    expect(buying.toQuery(), {
      'segment': 'options',
      'option_trade_type': 'option_buying',
    });
    const futures = AnalystSelection(segment: 'Futures');
    expect(futures.toQuery(), {'segment': 'futures'});
  });

  test('An instrument saved by an older app does not filter futures', () {
    final process = TradingProcessData.fromJson({
      'trading_segment': 'futures',
      'instrument': 'Sensex',
    });
    expect(AnalystSelection.fromProcess(process)!.toQuery(), {
      'segment': 'futures',
    });
  });

  test('A process from an older app filters by its option type only', () {
    final process = TradingProcessData.fromJson({
      'trading_segment': 'options',
      'instrument': 'Option Selling',
    });
    expect(AnalystSelection.fromProcess(process)!.toQuery(), {
      'segment': 'options',
      'option_trade_type': 'option_selling',
    });
  });

  test('No analyst is loaded before the selection is made', () async {
    final service = bySelection();
    final controller = await setupController(service);
    expect(service.requested, isEmpty);
    expect(controller.analysts, isEmpty);
  });

  test('Only analysts for the selection are listed and searchable', () async {
    final controller = await setupController(bySelection());
    await controller.setSelection(buying);
    expect(controller.analysts, [buyer]);

    controller.search('seller');
    await controller.runSearch();
    expect(controller.searchResults, isEmpty);

    await controller.setSelection(selling);
    expect(controller.analysts, [seller]);
    expect(controller.selectedAnalyst.value, seller);
  });

  test('A slow answer for an earlier selection is dropped', () async {
    final slow = Completer<List<Analyst>>();
    final controller = await setupController(
      FakeAnalystService(
        available: (s) => s == buying ? slow.future : Future.value([seller]),
      ),
    );
    unawaited(controller.setSelection(buying));
    await controller.setSelection(selling);
    slow.complete([buyer]);
    await Future<void>.delayed(Duration.zero);
    expect(controller.analysts, [seller]);
    expect(controller.isLoadingAnalysts.value, isFalse);
  });

  test('A subscription for another selection does not count', () async {
    final controller = await setupController(bySelection(subscribedTo: [2]));
    await controller.setSelection(buying);
    expect(controller.isSubscribed, isFalse);
    expect(controller.activeSubscriptionIds, isEmpty);
    expect(controller.selectAnalyst(buyer), isNull);

    await controller.setSelection(selling);
    expect(controller.isSubscribed, isTrue);
    expect(controller.activeSubscriptionIds, [102]);
  });

  test('Two subscriptions elsewhere leave no slot, and say so', () async {
    final controller = await setupController(bySelection(subscribedTo: [2, 3]));
    await controller.setSelection(buying);
    expect(controller.selectAnalyst(buyer), contains('maximum of 2'));
  });

  test('No analyst for the selection is explained', () async {
    final controller = await setupController(bySelection());
    await controller.setSelection(const AnalystSelection(segment: 'equity'));
    expect(controller.analysts, isEmpty);
    expect(controller.analystsError.value, contains('your selection'));
  });

  testWidgets('Equity and futures go straight to the trading setup', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = bySelection();
    await tester.runAsync(() => setupController(service));
    await tester.pumpWidget(
      MaterialApp(
        home: TradingProcessScreen(
          userId: '1',
          skipWelcome: true,
          instrumentService: FakeInstrumentService(failures: 9),
        ),
      ),
    );
    for (final segment in ['Equity [Stocks]', 'Futures']) {
      await tapAndSettle(tester, find.text(segment));
      await tapAndSettle(tester, find.text('Next'));
      expect(find.text('Select Trading Setup'), findsOneWidget);
      expect(find.text('Step 2 of 6'), findsOneWidget);
      await tapAndSettle(tester, find.byIcon(Icons.arrow_back_ios_new_rounded));
      expect(find.text('Trading Segment'), findsOneWidget);
    }
    expect(service.requested, const [
      AnalystSelection(segment: 'equity'),
      AnalystSelection(segment: 'futures'),
    ]);

    await tapAndSettle(tester, find.text('Next'));
    await tapAndSettle(tester, find.text('Next'));
    expect(find.text('Choose Your Analyst'), findsOneWidget);
    expect(find.text('Step 3 of 6'), findsOneWidget);
  });

  testWidgets('Options asks only buying or selling, loaded from the API', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = bySelection();
    await tester.runAsync(() => setupController(service));

    await tester.pumpWidget(
      MaterialApp(
        home: TradingProcessScreen(
          userId: '1',
          skipWelcome: true,
          instrumentService: FakeInstrumentService(failures: 1),
        ),
      ),
    );
    await tapAndSettle(tester, find.text('Options'));
    await tapAndSettle(tester, find.text('Next'));

    // First request fails; retry loads the choices.
    expect(find.text('No internet connection'), findsOneWidget);
    await tapAndSettle(tester, find.text('Try Again'));
    expect(find.text('Select Instrument'), findsNothing);
    expect(find.text('Nifty 50'), findsNothing);

    await tapAndSettle(tester, find.text('Next'));
    expect(find.text('Step 2 of 7'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));

    await tapAndSettle(tester, find.text('Option Buying'));
    await tapAndSettle(tester, find.text('Next'));
    expect(find.text('Step 3 of 7'), findsOneWidget);
    expect(service.requested, [buying]);

    await tapAndSettle(tester, find.text('Next'));
    await openFeatured(tester);
    expect(find.text('Buyer'), findsOneWidget);
    expect(find.text('Seller'), findsNothing);
  });
}
