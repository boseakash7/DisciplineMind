import 'package:discipline_mind/controller/trading_process_controller.dart';
import 'package:discipline_mind/model/trading_process_model.dart';
import 'package:discipline_mind/services/api/api_config.dart';
import 'package:discipline_mind/services/api/api_reponse.dart';
import 'package:discipline_mind/services/api/api_services.dart';
import 'package:discipline_mind/ui/main_home/process_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'support/analyst_step_actions.dart';

/// Buyer covers option buying and futures, Seller option selling.
class FakeEditApi extends ApiService {
  FakeEditApi({
    required this.subscribedTo,
    this.setupType = 'zeno_ai_signals',
    this.segment = 'options',
  });

  final String segment;
  bool get isOptions => segment == 'options';

  final List<int> subscribedTo;
  final String setupType;
  bool linked = true;
  final analystQueries = <Map<String, String>?>[];
  Map<String, String>? saved;

  static const names = {1: 'Buyer', 2: 'Seller'};

  ApiResponse<dynamic> _ok(Object payload) =>
      ApiResponse.success({'status': 'ok', 'payload': payload});

  Map<String, dynamic> get process => {
    'id': '9',
    'user_id': '1',
    'trading_segment': segment,
    'instrument': isOptions ? 'Option Buying' : 'Nifty 50',
    'option_trade_type': isOptions ? 'option_buying' : null,
    'trading_capital': '2000.00',
    'trades_per_day': '1',
    'market_entry_time': '09:15:00',
    'broking_app': 'zerodha',
    'status': 'completed',
    'trading_setup_type': setupType,
    if (linked)
      'analyst_subscriptions': [
        {
          'analyst_subscription_id': '101',
          'analyst_id': '1',
          'analyst_name': 'Buyer',
          'subscription_status': 'active',
        },
      ],
  };

  @override
  Future<ApiResponse<dynamic>> get(
    String endpoint, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    ApiEnvironment? environment,
  }) async {
    switch (endpoint) {
      case 'process/instruments':
        return _ok({
          'segment': segment,
          'instruments': isOptions
              ? const []
              : [
                  {'code': 'NIFTY50', 'name': 'Nifty 50'},
                  {'code': 'SENSEX', 'name': 'Sensex'},
                ],
          'option_trade_types': !isOptions
              ? const []
              : [
                  {'code': 'option_buying', 'name': 'Option Buying'},
                  {'code': 'option_selling', 'name': 'Option Selling'},
                ],
        });
      case 'analysts':
        analystQueries.add(queryParameters);
        final query = queryParameters ?? const {};
        final id = isOptions
            ? (query['option_trade_type'] == 'option_buying' ? 1 : 2)
            : 1;
        return _ok([
          if (names[id]!.contains(queryParameters?['q'] ?? ''))
            {'id': id, 'name': names[id]},
        ]);
      case 'analyst/subscriptions':
        return _ok([
          for (final id in subscribedTo)
            {
              'id': 100 + id,
              'analyst_id': id,
              'analyst_package_id': 1,
              'status': 'active',
            },
        ]);
    }
    return ApiResponse.error('unexpected GET $endpoint');
  }

  @override
  Future<ApiResponse<dynamic>> postFormData(
    String endpoint,
    Map<String, String> fields, {
    Map<String, String>? headers,
    Map<String, String>? cookies,
    bool usePersistedSessionCookie = true,
    ApiEnvironment? environment,
  }) async {
    if (endpoint == 'process/edit') saved = fields;
    return _ok(process);
  }
}

Future<void> openSheet(WidgetTester tester, FakeEditApi api) async {
  tester.view.physicalSize = const Size(760, 1700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Get.put<ApiService>(api);
  final controller = Get.put(TradingProcessController());
  controller.currentProcess.value = TradingProcessData.fromJson(api.process);
  addTearDown(() => Get.reset());

  await tester.pumpWidget(const GetMaterialApp(home: ProcessDetailScreen()));
  await tester.pumpAndSettle();
  await tapAndSettle(tester, find.text('EDIT PROCESS PARAMETERS'));
}

Finder inSheet(String text) =>
    find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

Future<void> save(WidgetTester tester) async {
  await tapAndSettle(tester, find.text('SAVE & UPDATE PROCESS'));
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.discipline_mind/app_block_manager'),
          (call) async => call.method == 'installedBrokers'
              ? {'com.zerodha.kite3': {}}
              : null,
        );
  });

  testWidgets('The segment is shown but cannot be changed', (tester) async {
    await openSheet(tester, FakeEditApi(subscribedTo: [1]));
    expect(inSheet('Options'), findsOneWidget);
    expect(inSheet('Futures'), findsNothing);
    expect(inSheet('Equity'), findsNothing);
  });

  testWidgets('Saving without changes keeps the analyst', (tester) async {
    final api = FakeEditApi(subscribedTo: [1]);
    await openSheet(tester, api);
    await save(tester);
    expect(api.saved!['analyst_subscription_ids'], '101');
    expect(api.saved!['trading_segment'], 'options');
    expect(api.saved!['option_trade_type'], 'option_buying');
  });

  testWidgets('Options asks buying or selling, futures asks nothing', (
    tester,
  ) async {
    await openSheet(tester, FakeEditApi(subscribedTo: [1]));
    expect(inSheet('Option Selling'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    Get.reset();

    final api = FakeEditApi(subscribedTo: [1], segment: 'futures');
    await openSheet(tester, api);
    expect(inSheet('Option Selling'), findsNothing);
    expect(inSheet('Nifty 50'), findsNothing);
    expect(inSheet('Buyer'), findsOneWidget);
    await save(tester);
    expect(api.saved!['analyst_subscription_ids'], '101');
    // Left out, so an instrument saved by an older app is kept.
    expect(api.saved!.containsKey('instrument'), isFalse);
  });

  testWidgets('Switching to selling drops an analyst for buying', (
    tester,
  ) async {
    final api = FakeEditApi(subscribedTo: [1]);
    await openSheet(tester, api);
    await tapAndSettle(tester, inSheet('Option Selling'));
    expect(inSheet('No analyst for this selection'), findsOneWidget);
    await tapAndSettle(tester, inSheet('Option Buying'));
    expect(inSheet('Buyer'), findsOneWidget);
  });

  testWidgets('A held subscription that covers the new choice is linked', (
    tester,
  ) async {
    final api = FakeEditApi(subscribedTo: [1, 2]);
    await openSheet(tester, api);
    await tapAndSettle(tester, inSheet('Option Selling'));
    expect(inSheet('Seller'), findsOneWidget);
    await save(tester);
    expect(api.saved!['analyst_subscription_ids'], '102');
    expect(api.saved!['option_trade_type'], 'option_selling');
  });

  testWidgets('Find analysts searches only those for the choices', (
    tester,
  ) async {
    final api = FakeEditApi(subscribedTo: [1]);
    await openSheet(tester, api);
    await tapAndSettle(tester, inSheet('Option Selling'));
    await tapAndSettle(tester, find.text('Find analysts'));
    expect(find.text('Featured Research Analysts'), findsOneWidget);
    expect(api.analystQueries.last, {
      'segment': 'options',
      'option_trade_type': 'option_selling',
    });

    await tapAndSettle(tester, find.text('Search & Follow RA Signals'));
    await tapAndSettle(tester, find.text('Next'));
    await tester.enterText(find.byType(TextField), 'er');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.analystQueries.last!['q'], 'er');
    expect(api.analystQueries.last!['option_trade_type'], 'option_selling');
    expect(find.text('Seller'), findsOneWidget);
    expect(find.text('Buyer'), findsNothing);
  });

  testWidgets('Own setup is offered only to a process already on it', (
    tester,
  ) async {
    await openSheet(
      tester,
      FakeEditApi(subscribedTo: const [])..linked = false,
    );
    expect(inSheet('Own Setup'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    Get.reset();

    final api = FakeEditApi(subscribedTo: const [], setupType: 'own_setup')
      ..linked = false;
    await openSheet(tester, api);
    await tapAndSettle(tester, inSheet('Zeno AI Signals'));
    await save(tester);
    expect(api.saved!['trading_setup_type'], 'zeno_ai_signals');
  });

  testWidgets('An unchanged setup type is not resent', (tester) async {
    final api = FakeEditApi(subscribedTo: const [], setupType: 'own_setup')
      ..linked = false;
    await openSheet(tester, api);
    await save(tester);
    expect(api.saved!.containsKey('trading_setup_type'), isFalse);
    expect(api.saved!['analyst_subscription_ids'], '');
  });
}
