import 'dart:io';

import 'package:discipline_mind/ui/widgets/broker_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('com.discipline_mind/app_block_manager');
  const kite = 'com.zerodha.kite3';
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Android declares every bundled broker without broad visibility', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, isNot(contains('QUERY_ALL_PACKAGES')));
    for (final broker in kBrokerCatalog) {
      expect(
        manifest,
        contains('<package android:name="${broker.packageName}"'),
      );
    }
  });

  Widget picker(ValueChanged<BrokerItem> select) => MaterialApp(
    home: Scaffold(
      body: BrokerGrid(
        brokers: kBrokerCatalog,
        selectedPackageName: null,
        onSelected: select,
      ),
    ),
  );

  testWidgets('uses device metadata and keeps catalog identity', (
    tester,
  ) async {
    BrokerItem? picked;
    final bytes = (await rootBundle.load(
      'assets/groww.png',
    )).buffer.asUint8List();
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'installedBrokers');
      expect(
        call.arguments['packages'],
        kBrokerCatalog.map((b) => b.packageName).toList(),
      );
      return {
        kite: {'label': 'Kite', 'icon': bytes},
        'unrelated.app': {'label': 'Other'},
      };
    });
    await tester.pumpWidget(picker((item) => picked = item));
    await tester.pumpAndSettle();
    expect(find.byType(BrokerGridTile), findsOneWidget);
    expect(find.text('Kite'), findsOneWidget);
    expect(tester.widget<Image>(find.byType(Image)).image, isA<MemoryImage>());
    await tester.tap(find.text('Kite'));
    expect(picked?.name, 'Zerodha');
    expect(picked?.packageName, kite);
  });

  testWidgets('empty or failed lookup never exposes the catalog and retries', (
    tester,
  ) async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      if (calls == 1) throw PlatformException(code: 'BROKER_LOOKUP');
      if (calls == 2) return {};
      return {kite: {}};
    });
    await tester.pumpWidget(picker((_) {}));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not check'), findsOneWidget);
    expect(find.byType(BrokerGridTile), findsNothing);
    await tester.tap(find.text('Check again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No supported'), findsOneWidget);
    expect(find.byType(BrokerGridTile), findsNothing);
    await tester.tap(find.text('Check again'));
    await tester.pumpAndSettle();
    expect(find.text('Zerodha'), findsOneWidget);
  });
}
