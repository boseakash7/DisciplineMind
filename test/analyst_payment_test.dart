import 'dart:async';

import 'package:discipline_mind/common/common.dart';
import 'package:discipline_mind/controller/analyst_subscription_controller.dart';
import 'package:discipline_mind/controller/credits_controller.dart';
import 'package:discipline_mind/model/analyst_models.dart';
import 'package:discipline_mind/model/coin_models.dart';
import 'package:discipline_mind/model/login_reponse_model.dart';
import 'package:discipline_mind/services/analyst_checkout.dart';
import 'package:discipline_mind/services/api/api_result.dart';
import 'package:discipline_mind/services/coin_purchase_service.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/analyst_subscription_step.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/analyst_subscriptions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'support/analyst_step_actions.dart';
import 'support/fake_analyst_service.dart';

class FakeCheckout extends AnalystCheckout {
  FakeCheckout(this.result);
  AnalystCheckoutResult result;
  final opened = <AnalystOrder>[];

  @override
  Future<AnalystCheckoutResult> pay(AnalystOrder order) async {
    opened.add(order);
    return result;
  }
}

class FakeWallet extends CoinPurchaseService {
  final wallet = Completer<CoinResult<CoinWallet>>();

  @override
  Future<CoinResult<CoinWallet>> fetchWallet({required String userId}) =>
      wallet.future;

  @override
  Future<CoinResult<List<CoinPackage>>> fetchPackages() async =>
      CoinResult.success(const []);

  @override
  Future<CoinResult<List<CoinOrderHistoryItem>>> fetchOrderHistory({
    required String userId,
  }) async => CoinResult.success(const []);
}

ApiResult<AnalystPaymentState> state(Map<String, dynamic> json) =>
    ApiResult.success(AnalystPaymentState.fromJson(json));

final order = state({
  'status': 'created',
  'razorpay_order_id': 'order_1',
  'razorpay_key_id': 'rzp_test_analyst1',
  'amount_paise': 19900,
  'currency': 'INR',
  'checkout': {'name': 'Pro Trader Analysis', 'description': '1 month'},
});
ApiResult<AnalystPaymentState> paid({bool mitcPending = false}) => state({
  'status': 'paid',
  'active_subscription_count': 1,
  'subscription': {
    'id': 101,
    'analyst_id': 1,
    'status': 'active',
    'mitc_pending': mitcPending,
  },
});
const success = AnalystCheckoutResult.paid(paymentId: 'pay_1', signature: 's');

void main() {
  tearDown(Get.reset);

  void bigScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<AnalystSubscriptionController> openReview(
    WidgetTester tester,
    FakeAnalystService service,
    FakeCheckout checkout, {
    bool mitcFirst = true,
  }) async {
    bigScreen(tester);
    final controller = Get.put(
      AnalystSubscriptionController(
        userId: '1',
        service: service,
        checkout: checkout,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnalystSubscriptionStep(
            controller: controller,
            stepIndex: null,
            onBack: controller.stepBack,
            onCompleted: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openFeatured(tester);
    await tapAndSettle(tester, find.text('Pro Trader Analysis'));
    expect(find.text('Monthly Fee:'), findsOneWidget);
    expect(find.textContaining('Next Month'), findsNothing);
    await tapAndSettle(tester, find.text('Subscribe'));
    if (mitcFirst) {
      await tapAndSettle(tester, find.byType(Checkbox));
      await tapAndSettle(tester, find.text('Accept & Continue'));
    }
    expect(find.textContaining('No auto-renewal'), findsOneWidget);
    return controller;
  }

  final payButton = find.text('Pay Advisory Fee ₹199');

  testWidgets('Review shows the real token balance', (tester) async {
    Common.userData.value = LoginResponseModel(payload: Payload(id: '1'));
    addTearDown(() => Common.userData.value = null);
    final coins = FakeWallet();
    Get.put(CreditsController(service: coins));
    final controller = await openReview(
      tester,
      FakeAnalystService(
        paymentRequired: true,
        packageTokens: 500,
        mitcBeforePayment: false,
      ),
      FakeCheckout(success),
      mitcFirst: false,
    );
    expect(controller.tokenBalance.value, 0);
    expect(controller.hasEnoughTokens, isFalse);

    coins.wallet.complete(
      CoinResult.success(
        const CoinWallet(userId: 1, coinBalance: 600, transactions: []),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.tokenBalance.value, 600);
    expect(find.text('Sufficient'), findsOneWidget);
  });

  testWidgets("Pays the analyst's own account, then activates", (tester) async {
    final service = FakeAnalystService(paymentRequired: true)
      ..payments.addAll([order, paid()]);
    final checkout = FakeCheckout(success);
    final controller = await openReview(tester, service, checkout);
    await tapAndSettle(tester, payButton);
    expect(checkout.opened.single.razorpayKeyId, 'rzp_test_analyst1');
    expect(checkout.opened.single.amountPaise, 19900);
    expect(service.paymentCalls, ['create mitc=true', 'verify order_1 pay_1']);
    expect(service.subscribedWithMitc, isNull);
    expect(controller.stage.value, AnalystSubscriptionStage.activated);
    expect(controller.activeSubscriptionIds, [101]);
  });

  testWidgets('Payment first continues to the MITC', (tester) async {
    final service = FakeAnalystService(
      paymentRequired: true,
      mitcBeforePayment: false,
    )..payments.addAll([order, paid(mitcPending: true)]);
    final controller = await openReview(
      tester,
      service,
      FakeCheckout(success),
      mitcFirst: false,
    );
    await tapAndSettle(tester, payButton);
    expect(service.paymentCalls.first, 'create mitc=false');
    expect(controller.stage.value, AnalystSubscriptionStage.terms);
    expect(controller.isSubscribed, isFalse);
  });

  testWidgets('A cancelled payment activates nothing', (tester) async {
    final service = FakeAnalystService(paymentRequired: true)
      ..payments.add(order);
    final controller = await openReview(
      tester,
      service,
      FakeCheckout(const AnalystCheckoutResult.failed('Payment cancelled')),
    );
    expect(await controller.confirmSubscription(), 'Payment cancelled');
    expect(service.paymentCalls, ['create mitc=true']);
    expect(controller.stage.value, AnalystSubscriptionStage.feeReview);
    expect(controller.isProcessingPayment.value, isFalse);
  });

  testWidgets('A lost confirmation is picked up without paying again', (
    tester,
  ) async {
    final service = FakeAnalystService(paymentRequired: true)
      ..payments.addAll([
        order,
        state({'status': 'pending'}),
        paid(),
      ]);
    final checkout = FakeCheckout(success);
    final controller = await openReview(tester, service, checkout);
    expect(
      await controller.confirmSubscription(),
      contains('will not be charged twice'),
    );
    expect(await controller.confirmSubscription(), isNull);
    expect(checkout.opened, hasLength(1));
    expect(controller.stage.value, AnalystSubscriptionStage.activated);
  });

  testWidgets('A refunded payment says so and activates nothing', (
    tester,
  ) async {
    final service = FakeAnalystService(paymentRequired: true)
      ..payments.addAll([
        order,
        state({'status': 'refunded', 'message': 'It is being refunded.'}),
      ]);
    final controller = await openReview(tester, service, FakeCheckout(success));
    expect(await controller.confirmSubscription(), 'It is being refunded.');
    expect(controller.stage.value, AnalystSubscriptionStage.feeReview);
    expect(controller.activeSubscriptions, isEmpty);
  });

  AnalystSubscription row(int id, String status, Duration left) =>
      AnalystSubscription.fromJson({
        'id': id,
        'analyst_id': 1,
        'status': status,
        'analyst_name': 'Pro Trader Analysis',
        'expires_at': DateTime.now().add(left).millisecondsSinceEpoch ~/ 1000,
      });

  Future<void> pumpHistory(WidgetTester tester, FakeAnalystService service) {
    bigScreen(tester);
    return tester.pumpWidget(
      MaterialApp(
        home: AnalystSubscriptionsScreen(userId: '1', service: service),
      ),
    );
  }

  testWidgets('An ended month can be renewed, once, from its latest row', (
    tester,
  ) async {
    await pumpHistory(
      tester,
      FakeAnalystService(
        paymentRequired: true,
        history: [
          row(2, 'active', const Duration(days: -1)),
          row(1, 'expired', const Duration(days: -40)),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text('Renew for 1 Month'));
    expect(find.text('Subscription Fee'), findsOneWidget);
    expect(find.text('Subscribe'), findsOneWidget);
  });

  testWidgets('A running month has no renew button', (tester) async {
    await pumpHistory(
      tester,
      FakeAnalystService(
        history: [
          row(2, 'active', const Duration(days: 9)),
          row(1, 'expired', const Duration(days: -40)),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Renew for 1 Month'), findsNothing);
  });
}
