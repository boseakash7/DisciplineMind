import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../model/analyst_models.dart';
import '../model/process_instrument_model.dart';
import 'api/api_reponse.dart';
import 'api/api_result.dart';
import 'api/api_services.dart';
import 'api/api_url.dart';

/// Thin, stateless wrapper over the analyst subscription endpoints.
///
/// [ApiService] already unwraps `{"status":"ok","payload":…}` and turns
/// `"status":"nok"` into an error carrying the payload string, so this layer
/// only pulls `payload` out and maps it onto a model.
class AnalystService {
  AnalystService({ApiService? api}) : _injected = api;

  final ApiService? _injected;

  ApiService get _api =>
      _injected ??
      (Get.isRegistered<ApiService>()
          ? Get.find<ApiService>()
          : Get.put(ApiService(), permanent: true));

  static Object? _payloadOf(ApiResponse<dynamic> response) {
    final data = response.data;
    return data is Map ? data['payload'] : null;
  }

  static ApiResult<T> _map<T>(
    ApiResponse<dynamic> response,
    String context,
    T Function(Object? payload) build,
  ) {
    if (!response.isSuccess) {
      return ApiResult<T>.failure(
        response.errorMessage ?? 'Something went wrong. Please try again.',
      );
    }
    try {
      return ApiResult<T>.success(build(_payloadOf(response)));
    } catch (e, stack) {
      debugPrint('[AnalystService] $context parse failed: $e\n$stack');
      return ApiResult<T>.failure('Unexpected response from server.');
    }
  }

  /// `GET /analysts` — active analysts, ordered by `sort_order`. With a
  /// [selection], only those available for it; with a [query], only those
  /// whose name or SEBI number contains it.
  Future<ApiResult<List<Analyst>>> fetchAnalysts({
    AnalystSelection? selection,
    String? query,
  }) async {
    final response = await _api.get(
      ApiUrl.analysts,
      queryParameters: selection == null && query == null
          ? null
          : {...?selection?.toQuery(), 'q': ?query},
    );
    return _map(response, 'analysts', (payload) {
      if (payload is! List) return const <Analyst>[];
      return payload
          .whereType<Map>()
          .map((item) => Analyst.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    });
  }

  /// `GET /analyst/details` — profile plus active packages.
  Future<ApiResult<AnalystDetails>> fetchDetails(int analystId) async {
    final response = await _api.get(
      ApiUrl.analystDetails,
      queryParameters: {'analyst_id': analystId.toString()},
    );
    return _map(response, 'analyst/details', (payload) {
      if (payload is! Map) {
        throw const FormatException('Missing analyst details payload');
      }
      return AnalystDetails.fromJson(Map<String, dynamic>.from(payload));
    });
  }

  /// `POST /analyst/subscribe` — activates the package directly. Calling it
  /// again for the same active package returns the existing subscription.
  /// [mitcAccepted] says the user already accepted the MITC.
  Future<ApiResult<AnalystSubscriptionReceipt>> subscribe({
    required int userId,
    required int analystId,
    required int packageId,
    required bool mitcAccepted,
  }) async {
    final response = await _api.postJson(ApiUrl.analystSubscribe, {
      'user_id': userId,
      'analyst_id': analystId,
      'package_id': packageId,
      'mitc_accepted': mitcAccepted,
    });
    return _map(response, 'analyst/subscribe', (payload) {
      if (payload is! Map) {
        throw const FormatException('Missing subscription payload');
      }
      return AnalystSubscriptionReceipt.fromJson(
        Map<String, dynamic>.from(payload),
      );
    });
  }

  /// `POST /analyst/order/create` — the order to pay, or the receipt when an
  /// earlier payment had already gone through.
  Future<ApiResult<AnalystPaymentState>> createOrder({
    required int userId,
    required int analystId,
    required int packageId,
    required bool mitcAccepted,
  }) => _payment(ApiUrl.analystOrderCreate, {
    'user_id': userId,
    'analyst_id': analystId,
    'package_id': packageId,
    'mitc_accepted': mitcAccepted,
  });

  /// `POST /analyst/order/verify` — safe to repeat.
  Future<ApiResult<AnalystPaymentState>> verifyOrder({
    required int userId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) => _payment(ApiUrl.analystOrderVerify, {
    'user_id': userId,
    'razorpay_order_id': razorpayOrderId,
    'razorpay_payment_id': razorpayPaymentId,
    'razorpay_signature': razorpaySignature,
  });

  Future<ApiResult<AnalystPaymentState>> _payment(
    String url,
    Map<String, dynamic> body,
  ) async {
    final response = await _api.postJson(url, body);
    return _map(response, url, (payload) {
      if (payload is! Map) throw const FormatException('Missing payment');
      return AnalystPaymentState.fromJson(Map<String, dynamic>.from(payload));
    });
  }

  /// `POST /analyst/mitc/sign` — the link to sign the MITC, or with [check]
  /// only whether Digio has the signature. Safe to repeat.
  Future<ApiResult<MitcSigning>> signMitc({
    required int userId,
    required int analystId,
    bool check = false,
  }) async {
    final response = await _api.postJson(ApiUrl.analystMitcSign, {
      'user_id': userId,
      'analyst_id': analystId,
      'check': check,
    });
    return _map(response, 'analyst/mitc/sign', (payload) {
      if (payload is! Map) throw const FormatException('Missing signing');
      return MitcSigning.fromJson(Map<String, dynamic>.from(payload));
    });
  }

  /// `POST /analyst/mitc/accept` — for analysts whose MITC follows the
  /// payment. Safe to repeat.
  Future<ApiResult<void>> acceptMitc({
    required int userId,
    required int subscriptionId,
  }) async {
    final response = await _api.postJson(ApiUrl.analystMitcAccept, {
      'user_id': userId,
      'subscription_id': subscriptionId,
    });
    return _map(response, 'analyst/mitc/accept', (_) {});
  }

  /// `POST /analyst/follow` — resumes delivery for an analyst the user is
  /// still subscribed to. Only signals sent after this arrive; the ones
  /// missed while unfollowed are gone.
  Future<ApiResult<AnalystFollowState>> follow({
    required int userId,
    required int analystId,
  }) {
    return _setFollowing(
      url: ApiUrl.analystFollow,
      context: 'analyst/follow',
      userId: userId,
      analystId: analystId,
    );
  }

  /// `POST /analyst/unfollow` — stops this analyst's pending flow and future
  /// signals. The subscription stays active, so the card stays on screen.
  Future<ApiResult<AnalystFollowState>> unfollow({
    required int userId,
    required int analystId,
  }) {
    return _setFollowing(
      url: ApiUrl.analystUnfollow,
      context: 'analyst/unfollow',
      userId: userId,
      analystId: analystId,
    );
  }

  /// Both follow endpoints take the same body and answer with the same
  /// payload, so they only differ by URL.
  Future<ApiResult<AnalystFollowState>> _setFollowing({
    required String url,
    required String context,
    required int userId,
    required int analystId,
  }) async {
    final response = await _api.postJson(url, {
      'user_id': userId,
      'analyst_id': analystId,
    });
    return _map(response, context, (payload) {
      if (payload is! Map) {
        throw const FormatException('Missing follow payload');
      }
      return AnalystFollowState.fromJson(Map<String, dynamic>.from(payload));
    });
  }

  /// `GET /analyst/subscriptions` — history, newest first.
  Future<ApiResult<List<AnalystSubscription>>> fetchSubscriptions(
    int userId,
  ) async {
    final response = await _api.get(
      ApiUrl.analystSubscriptions,
      queryParameters: {'user_id': userId.toString()},
    );
    return _map(response, 'analyst/subscriptions', (payload) {
      if (payload is! List) return const <AnalystSubscription>[];
      return payload
          .whereType<Map>()
          .map(
            (item) =>
                AnalystSubscription.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();
    });
  }
}
