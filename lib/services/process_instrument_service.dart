import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../model/process_instrument_model.dart';
import 'api/api_result.dart';
import 'api/api_services.dart';
import 'api/api_url.dart';

/// Loads the instruments the setup flow offers for a trading segment.
class ProcessInstrumentService {
  const ProcessInstrumentService();

  ApiService get _api => Get.isRegistered<ApiService>()
      ? Get.find<ApiService>()
      : Get.put(ApiService(), permanent: true);

  Future<ApiResult<InstrumentChoices>> fetch(String segment) async {
    final response = await _api.get(
      ApiUrl.processInstruments,
      queryParameters: {'segment': segment.toLowerCase()},
    );
    if (!response.isSuccess) {
      return ApiResult.failure(
        response.errorMessage ?? 'Something went wrong. Please try again.',
      );
    }

    try {
      final payload = (response.data as Map)['payload'] as Map;
      final choices = InstrumentChoices.fromJson(
        Map<String, dynamic>.from(payload),
      );
      // Options offers buying and selling instead of instruments.
      return choices.instruments.isEmpty && choices.optionTradeTypes.isEmpty
          ? ApiResult.failure('No instruments are available right now.')
          : ApiResult.success(choices);
    } catch (e, stack) {
      debugPrint('[ProcessInstrumentService] parse failed: $e\n$stack');
      return ApiResult.failure('Unexpected response from server.');
    }
  }
}
