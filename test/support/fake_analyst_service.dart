import 'package:discipline_mind/model/analyst_models.dart';
import 'package:discipline_mind/model/process_instrument_model.dart';
import 'package:discipline_mind/services/analyst_service.dart';
import 'package:discipline_mind/services/api/api_result.dart';
import 'package:discipline_mind/services/process_instrument_service.dart';

Analyst fakeAnalyst(int id, String name, {bool featured = true}) =>
    Analyst.fromJson({
      'is_featured': featured,
      'id': id,
      'code': 'A$id',
      'name': name,
      'sebi_registration_no': 'INH00000$id',
      'sebi_badge': 'SEBI Registered',
      'starting_price': 199,
    });

/// Answers like the analyst endpoints, without a network.
class FakeAnalystService extends AnalystService {
  FakeAnalystService({
    this.available,
    this.subscribedTo = const [],
    this.mitcBeforePayment = true,
    this.pendingMitc = false,
    this.paymentRequired = false,
    this.signRequired = false,
    this.history,
  });

  final bool paymentRequired;
  final bool signRequired;

  /// Whether Digio has the signature, and the sign calls made.
  bool signed = false;
  final signCalls = <String>[];

  @override
  Future<ApiResult<MitcSigning>> signMitc({
    required int userId,
    required int analystId,
    bool check = false,
  }) async {
    signCalls.add(check ? 'check' : 'start');
    return ApiResult.success(
      MitcSigning.fromJson({
        'status': signed ? 'signed' : 'pending',
        'sign_url': signed || check ? null : 'https://ext.digio.in/#/DID1',
        'return_url': 'https://mitc-signed.invalid/',
      }),
    );
  }

  /// Answers for the order and verify calls, in turn.
  final payments = <ApiResult<AnalystPaymentState>>[];
  final paymentCalls = <String>[];

  /// Replaces the rows built from [subscribedTo].
  final List<AnalystSubscription>? history;

  /// Analysts for a selection; one analyst for everything when null.
  final Future<List<Analyst>> Function(AnalystSelection? selection)? available;

  /// Analyst ids the user already holds an active subscription to.
  final List<int> subscribedTo;

  final bool mitcBeforePayment;

  /// Whether a payment-first subscription still waits for the MITC.
  bool pendingMitc;

  /// What `subscribe` was told, and how many MITC calls fail first.
  bool? subscribedWithMitc;
  int mitcFailures = 0;
  final acceptedMitc = <int>[];
  final queries = <String>[];

  final requested = <AnalystSelection?>[];

  AnalystSubscription _subscription(int analystId) =>
      AnalystSubscription.fromJson({
        'id': 100 + analystId,
        'user_id': 1,
        'analyst_id': analystId,
        'analyst_package_id': 1,
        'status': 'active',
        'ai_tokens_required': 0,
        'mitc_pending': pendingMitc,
      });

  @override
  Future<ApiResult<List<Analyst>>> fetchAnalysts({
    AnalystSelection? selection,
    String? query,
  }) async {
    query == null ? requested.add(selection) : queries.add(query);
    final list =
        await available?.call(selection) ??
        [fakeAnalyst(1, 'Pro Trader Analysis')];
    return ApiResult.success([
      for (final item in list)
        if (item.name.toLowerCase().contains((query ?? '').toLowerCase())) item,
    ]);
  }

  @override
  Future<ApiResult<void>> acceptMitc({
    required int userId,
    required int subscriptionId,
  }) async {
    if (mitcFailures > 0) {
      mitcFailures--;
      return ApiResult.failure('No internet connection');
    }
    acceptedMitc.add(subscriptionId);
    return ApiResult.success(null);
  }

  @override
  Future<ApiResult<AnalystDetails>> fetchDetails(int analystId) async =>
      ApiResult.success(
        AnalystDetails.fromJson({
          'analyst': {
            'id': analystId,
            'name': 'Pro Trader Analysis',
            'sebi_badge': 'SEBI Registered',
            'mitc_before_payment': mitcBeforePayment,
            'mitc_sign_required': signRequired,
          },
          'payment_required': paymentRequired,
          'packages': [
            {
              'id': 1,
              'analyst_id': analystId,
              'name': 'Monthly',
              'price': 199,
              'validity_days': 30,
              'ai_tokens_required': 0,
            },
          ],
        }),
      );

  @override
  Future<ApiResult<List<AnalystSubscription>>> fetchSubscriptions(
    int userId,
  ) async => ApiResult.success(
    history ?? [for (final id in subscribedTo) _subscription(id)],
  );

  @override
  Future<ApiResult<AnalystPaymentState>> createOrder({
    required int userId,
    required int analystId,
    required int packageId,
    required bool mitcAccepted,
  }) async {
    paymentCalls.add('create mitc=$mitcAccepted');
    return payments.removeAt(0);
  }

  @override
  Future<ApiResult<AnalystPaymentState>> verifyOrder({
    required int userId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    paymentCalls.add('verify $razorpayOrderId $razorpayPaymentId');
    return payments.removeAt(0);
  }

  @override
  Future<ApiResult<AnalystSubscriptionReceipt>> subscribe({
    required int userId,
    required int analystId,
    required int packageId,
    required bool mitcAccepted,
  }) async {
    subscribedWithMitc = mitcAccepted;
    return ApiResult.success(
      AnalystSubscriptionReceipt.fromJson({
        'subscription': {
          'id': 100 + analystId,
          'user_id': userId,
          'analyst_id': analystId,
          'analyst_package_id': packageId,
          'status': 'active',
          'mitc_pending': !mitcAccepted,
        },
        'active_subscription_count': 1,
      }),
    );
  }
}

/// The three indices, or buying and selling for options, like the backend.
class FakeInstrumentService extends ProcessInstrumentService {
  FakeInstrumentService({this.failures = 0});

  /// How many requests fail before one succeeds.
  int failures;

  @override
  Future<ApiResult<InstrumentChoices>> fetch(String segment) async {
    if (failures > 0) {
      failures--;
      return ApiResult.failure('No internet connection');
    }
    return ApiResult.success(
      InstrumentChoices.fromJson({
        'segment': segment.toLowerCase(),
        'instruments': segment == 'Options'
            ? const []
            : [
                {'code': 'NIFTY50', 'name': 'Nifty 50'},
                {'code': 'BANKNIFTY', 'name': 'BankNifty'},
                {'code': 'SENSEX', 'name': 'Sensex'},
              ],
        'option_trade_types': segment == 'Options'
            ? [
                {'code': 'option_buying', 'name': 'Option Buying'},
                {'code': 'option_selling', 'name': 'Option Selling'},
              ]
            : const [],
      }),
    );
  }
}
