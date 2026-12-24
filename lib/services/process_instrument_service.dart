import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../model/process_instrument_model.dart';
import 'api/api_result.dart';
import 'api/api_services.dart';
import 'api/api_url.dart';

/// Loads the buying and selling choices of the options segment. Equity and
/// futures have no such choice.
class ProcessInstrumentService {
  const ProcessInstrumentService();

  ApiService get _api => Get.isRegistered<ApiService>()
      ? Get.find<ApiService>()
      : Get.put(ApiService(), permanent: true);

  Future<ApiResult<List<OptionTradeType>>> fetchOptionTradeTypes() async {
    final response = await _api.get(
      ApiUrl.processInstruments,
      queryParameters: const {'segment': 'options'},
    );
    if (!response.isSuccess) {
      return ApiResult.failure(
        response.errorMessage ?? 'Something went wrong. Please try again.',
      );
    }

    try {
      final rows =
          ((response.data as Map)['payload'] as Map)['option_trade_types']
              as List;
      final choices = [
        for (final row in rows)
          OptionTradeType.fromJson(Map<String, dynamic>.from(row as Map)),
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
