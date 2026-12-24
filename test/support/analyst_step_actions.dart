import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder.hitTestable().first);
  await tester.pumpAndSettle();
}

/// From "Choose Your Analyst" to the featured list.
Future<void> openFeatured(WidgetTester tester) async {
  await tapAndSettle(tester, find.text('Featured Research Analysts'));
  await tapAndSettle(tester, find.text('Next'));
}

/// Subscribes to the analyst [FakeAnalystService] offers, MITC first.
Future<void> completeAnalystSubscription(WidgetTester tester) async {
  await openFeatured(tester);
  await tapAndSettle(tester, find.text('Pro Trader Analysis'));
  await tapAndSettle(tester, find.text('Subscribe'));
  await tapAndSettle(tester, find.byType(Checkbox));
  await tapAndSettle(tester, find.text('Accept & Continue'));
  await tapAndSettle(tester, find.text('Confirm Subscription'));
  await tapAndSettle(tester, find.text('Continue'));
}
