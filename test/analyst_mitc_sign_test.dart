import 'package:discipline_mind/controller/analyst_subscription_controller.dart';
import 'package:discipline_mind/model/analyst_models.dart';
import 'package:discipline_mind/services/mitc_signer.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/analyst_subscription_step.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'support/analyst_step_actions.dart';
import 'support/fake_analyst_service.dart';

class FakeSigner extends MitcSigner {
  FakeSigner(this.onOpen);
  void Function() onOpen;
  final opened = <String>[];

  @override
  Future<void> open(MitcSigning signing) async {
    opened.add(signing.signUrl!);
    onOpen();
  }
}

void main() {
  tearDown(Get.reset);
  final sign = find.text('Sign with Aadhaar');

  Future<AnalystSubscriptionController> open(
    WidgetTester tester,
    FakeAnalystService service,
    FakeSigner signer,
  ) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = Get.put(
      AnalystSubscriptionController(
        userId: '1',
        service: service,
        signer: signer,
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
    await tapAndSettle(tester, find.text('Subscribe'));
    return controller;
  }

  testWidgets('MITC first: closing without signing does not continue', (
    tester,
  ) async {
    final service = FakeAnalystService(signRequired: true);
    final signer = FakeSigner(() {});
    final controller = await open(tester, service, signer);
    expect(find.text('Accept & Continue'), findsNothing);
    await tapAndSettle(tester, find.byType(Checkbox));
    await tapAndSettle(tester, sign);
    expect(controller.stage.value, AnalystSubscriptionStage.terms);

    signer.onOpen = () => service.signed = true;
    await tapAndSettle(tester, sign);
    expect(signer.opened, hasLength(2));
    expect(service.signCalls, ['start', 'check', 'start', 'check']);
    expect(controller.stage.value, AnalystSubscriptionStage.feeReview);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('A renewal uses the signature that is already there', (
    tester,
  ) async {
    final service = FakeAnalystService(signRequired: true)..signed = true;
    final signer = FakeSigner(() {});
    final controller = await open(tester, service, signer);
    await tapAndSettle(tester, find.byType(Checkbox));
    await tapAndSettle(tester, sign);
    expect(signer.opened, isEmpty);
    expect(controller.stage.value, AnalystSubscriptionStage.feeReview);
  });

  testWidgets('Payment first: signing finishes the subscription', (
    tester,
  ) async {
    final service = FakeAnalystService(
      signRequired: true,
      mitcBeforePayment: false,
    );
    final signer = FakeSigner(() => service.signed = true);
    final controller = await open(tester, service, signer);
    await tapAndSettle(tester, find.text('Confirm Subscription'));
    expect(controller.isSubscribed, isFalse);
    await tapAndSettle(tester, find.byType(Checkbox));
    await tapAndSettle(tester, sign);
    expect(service.acceptedMitc, [101]);
    expect(controller.stage.value, AnalystSubscriptionStage.activated);
    expect(controller.isSubscribed, isTrue);
  });
}
