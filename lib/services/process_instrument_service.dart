import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../model/process_instrument_model.dart';
import 'api/api_result.dart';
import 'api/api_services.dart';
import 'api/api_url.dart';

/// Loads the choices the setup flow offers within a trading segment.
class ProcessInstrumentService {
  const ProcessInstrumentService();

  ApiService get _api => Get.isRegistered<ApiService>()
      ? Get.find<ApiService>()
      : Get.put(ApiService(), permanent: true);

  /// Buying and selling, for the options segment.
  Future<ApiResult<List<OptionTradeType>>> fetchOptionTradeTypes() =>
      _fetch('options', 'option_trade_types', OptionTradeType.fromJson);

  /// The indices an own setup in equity or futures can follow.
  Future<ApiResult<List<ProcessInstrument>>> fetchInstruments(String segment) =>
      _fetch(segment.toLowerCase(), 'instruments', ProcessInstrument.fromJson);

  Future<ApiResult<List<T>>> _fetch<T>(
    String segment,
    String key,
    T Function(Map<String, dynamic>) fromJson,
  ) async {
    final response = await _api.get(
      ApiUrl.processInstruments,
      queryParameters: {'segment': segment},
    );
    if (!response.isSuccess) {
      return ApiResult.failure(
        response.errorMessage ?? 'Something went wrong. Please try again.',
      );
    }

    try {
      final rows = ((response.data as Map)['payload'] as Map)[key] as List;
      final choices = [
        for (final row in rows) fromJson(Map<String, dynamic>.from(row as Map)),
      ];
      return choices.isEmpty
          ? ApiResult.failure('No choices are available right now.')
          : ApiResult.success(choices);
    } catch (e, stack) {
      debugPrint('[ProcessInstrumentService] parse failed: $e\n$stack');
      return ApiResult.failure('Unexpected response from server.');
    }
  }
}
