import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../model/analyst_models.dart';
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

  /// `GET /analysts` — active analysts, ordered by `sort_order`.
  Future<ApiResult<List<Analyst>>> fetchAnalysts() async {
    final response = await _api.get(ApiUrl.analysts);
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
  Future<ApiResult<AnalystSubscriptionReceipt>> subscribe({
    required int userId,
    required int analystId,
    required int packageId,
  }) async {
    final response = await _api.postJson(ApiUrl.analystSubscribe, {
      'user_id': userId,
      'analyst_id': analystId,
      'package_id': packageId,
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
