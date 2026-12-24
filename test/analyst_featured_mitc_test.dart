import 'dart:async';

import 'package:discipline_mind/controller/analyst_subscription_controller.dart';
import 'package:discipline_mind/model/analyst_models.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/analyst_subscription_step.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'support/analyst_step_actions.dart';
import 'support/fake_analyst_service.dart';

void main() {
  final star = fakeAnalyst(1, 'Star Desk');
  final plain = fakeAnalyst(2, 'Plain Desk', featured: false);

  Future<AnalystSubscriptionController> start(
    FakeAnalystService service, {
    int limit = 2,
  }) async {
    final controller = Get.put(
      AnalystSubscriptionController(
        userId: '1',
        service: service,
        subscriptionLimit: limit,
      ),
    );
    addTearDown(Get.reset);
    await Future<void>.delayed(Duration.zero);
    return controller;
  }

  Future<int Function()> pumpStep(
    WidgetTester tester,
    AnalystSubscriptionController controller,
  ) async {
    var completed = 0;
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnalystSubscriptionStep(
            controller: controller,
            stepIndex: null,
            onBack: controller.stepBack,
            onCompleted: () => completed++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return () => completed;
  }

  test('An older backend without the fields features everyone, MITC first', () {
    final analyst = Analyst.fromJson({'id': 1, 'name': 'A'});
    expect(analyst.isFeatured, isTrue);
    expect(analyst.mitcBeforePayment, isTrue);
  });

  test(
    'Featured lists only featured analysts, search finds the rest',
    () async {
      final service = FakeAnalystService(available: (_) async => [star, plain]);
      final controller = await start(service);
      expect(controller.featuredAnalysts, [star]);

      controller.search('pla');
      expect(controller.isSearching.value, isTrue);
      controller.search('plain');
      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(service.queries, ['plain'], reason: 'one call after typing stops');
      expect(controller.searchResults, [plain]);
    },
  );

  test('A slow answer for earlier search text is dropped', () async {
    final slow = Completer<List<Analyst>>();
    var calls = 0;
    final controller = await start(
      FakeAnalystService(
        available: (_) => ++calls == 2 ? slow.future : Future.value([plain]),
      ),
    );
    controller.search('desk');
    unawaited(controller.runSearch());
    controller.search('');
    slow.complete([plain]);
    await Future<void>.delayed(Duration.zero);
    expect(controller.searchResults, isEmpty);
    expect(controller.isSearching.value, isFalse);
  });

  testWidgets('No featured analyst points to Search', (tester) async {
    final controller = await tester.runAsync(
      () => start(FakeAnalystService(available: (_) async => [plain])),
    );
    await pumpStep(tester, controller!);
    await openFeatured(tester);
    expect(find.text('Plain Desk'), findsNothing);
    expect(find.textContaining('use Search'), findsOneWidget);
  });

  testWidgets('MITC first: accepted, then paid', (tester) async {
    final service = FakeAnalystService();
    final controller = await tester.runAsync(() => start(service));
    final completed = await pumpStep(tester, controller!);
    await completeAnalystSubscription(tester);
    expect(service.subscribedWithMitc, isTrue);
    expect(service.acceptedMitc, isEmpty);
    expect(completed(), 1);
  });

  testWidgets('Payment first: paid, then the MITC, which can be retried', (
    tester,
  ) async {
    final service = FakeAnalystService(mitcBeforePayment: false)
      ..mitcFailures = 1;
    final controller = await tester.runAsync(() => start(service));
    await pumpStep(tester, controller!);
    await openFeatured(tester);
    await tapAndSettle(tester, find.text('Pro Trader Analysis'));
    await tapAndSettle(tester, find.text('Subscribe'));
    await tapAndSettle(tester, find.text('Confirm Subscription'));
    expect(service.subscribedWithMitc, isFalse);
    expect(find.textContaining('Payment successful'), findsOneWidget);
    expect(controller.isSubscribed, isFalse);

    await tapAndSettle(tester, find.byType(Checkbox));
    await tapAndSettle(tester, find.text('Accept & Continue'));
    expect(controller.stage.value, AnalystSubscriptionStage.terms);
    await tapAndSettle(tester, find.text('Accept & Continue'));
    expect(service.acceptedMitc, [101]);
    expect(controller.stage.value, AnalystSubscriptionStage.activated);
    expect(controller.activeSubscriptionIds, [101]);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Leaving before the MITC brings it back, without paying again', (
    tester,
  ) async {
    final service = FakeAnalystService(
      mitcBeforePayment: false,
      subscribedTo: [1],
      pendingMitc: true,
    );
    final controller = await tester.runAsync(() => start(service, limit: 1));
    await pumpStep(tester, controller!);
    expect(controller.activeSubscriptionIds, isEmpty);
    expect(controller.canSubscribeToMore, isFalse);

    await openFeatured(tester);
    await tapAndSettle(tester, find.text('Pro Trader Analysis'));
    await tapAndSettle(tester, find.text('Next'));
    await tapAndSettle(tester, find.byType(Checkbox));
    await tapAndSettle(tester, find.text('Accept & Continue'));
    expect(service.subscribedWithMitc, isNull);
    expect(service.acceptedMitc, [101]);
    expect(controller.isSubscribed, isTrue);
  });
}
