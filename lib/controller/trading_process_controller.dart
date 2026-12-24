import 'package:discipline_mind/ui/widgets/broker_catalog.dart';
import 'dart:async';

import 'package:discipline_mind/common/common.dart';
import 'package:discipline_mind/model/trading_process_model.dart';
import 'package:discipline_mind/services/api/api_config.dart';
import 'package:discipline_mind/services/api/api_services.dart';
import 'package:discipline_mind/services/api/api_url.dart';
import 'package:discipline_mind/services/app_diagnostic_logger.dart';
import 'package:discipline_mind/ui/widgets/app_toast.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

class TradingProcessController extends GetxController {
  final ApiService _apiService = Get.find<ApiService>();

  final Rx<TradingProcessData?> currentProcess = Rx<TradingProcessData?>(null);
  final RxBool isLoading = false.obs;
  final RxBool isUpdating = false.obs;
  final RxString errorMessage = ''.obs;

  @override
  void onInit() {
    super.onInit();
    final uid = Common.userData.value?.payload?.id?.toString();
    if (uid != null && uid.isNotEmpty) {
      fetchProcess(userId: uid);
    }
  }

  /// Fetch user process details
  Future<TradingProcessData?> fetchProcess({String? userId}) async {
    final effectiveUserId =
        userId ?? Common.userData.value?.payload?.id?.toString();
    if (effectiveUserId == null || effectiveUserId.isEmpty) {
      errorMessage.value = 'User not logged in';
      return null;
    }

    try {
      isLoading.value = true;
      errorMessage.value = '';

      final response = await _apiService.postFormData(ApiUrl.processFetch, {
        'user_id': effectiveUserId,
      });

      if (response.isSuccess && response.data != null) {
        final dynamic raw = response.data;
        if (raw is Map<String, dynamic>) {
          final res = TradingProcessResponse.fromJson(raw);
          if (res.status == 'ok' && res.payload != null) {
            currentProcess.value = res.payload;
            ApiConfig.activeSetupType = res.payload!.tradingSetupType;
            unawaited(
              AppDiagnosticLogger.logProcessStatus(
                source: 'process/fetch',
                userId: effectiveUserId,
                processCreated: true,
                processId: res.payload!.id,
                processStatus: res.payload!.status,
                mindControlActive: res.payload!.isMindControllActive,
                processOverlaySetting: res.payload!.permissionOverlayEnabled,
                processUsageStatsSetting:
                    res.payload!.permissionUsageStatsEnabled,
              ),
            );
            return res.payload;
          } else {
            unawaited(
              AppDiagnosticLogger.logProcessStatus(
                source: 'process/fetch',
                userId: effectiveUserId,
                processCreated: false,
              ),
            );
            errorMessage.value = res.message ?? 'No active process found';
          }
        } else {
          unawaited(
            AppDiagnosticLogger.logProcessStatus(
              source: 'process/fetch',
              userId: effectiveUserId,
              processCreated: null,
            ),
          );
          errorMessage.value = 'Invalid process response';
        }
      } else {
        unawaited(
          AppDiagnosticLogger.logProcessStatus(
            source: 'process/fetch',
            userId: effectiveUserId,
            processCreated: null,
          ),
        );
        errorMessage.value = response.errorMessage ?? 'Failed to fetch process';
      }
    } catch (e) {
      debugPrint('[TradingProcessController] fetchProcess error: $e');
      unawaited(
        AppDiagnosticLogger.logProcessStatus(
          source: 'process/fetch',
          userId: effectiveUserId,
          processCreated: null,
        ),
      );
      errorMessage.value = 'Error fetching process details';
    } finally {
      isLoading.value = false;
    }
    return currentProcess.value;
  }

  /// Edit / Update existing process
  Future<bool> editProcess({
    required String processId,
    required String tradingSegment,

    /// Omit to leave the process type as it is. Only `zeno_ai_signals` and
    /// `own_setup` are accepted; the analyst selection is independent of it
    /// and is changed through [analystSubscriptionIds].
    String? tradingSetupType,

    /// The index of an own setup in equity or futures; null leaves the saved
    /// one as it is.
    String? instrument,

    /// `option_buying` or `option_selling`; null outside options.
    String? optionTradeType,
    required String tradingCapital,
    required String tradesPerDay,
    required String maxRiskPercent,
    required String marketEntryTime,
    required String brokingApp,
    String permissionOverlayEnabled = '1',
    String permissionUsageStatsEnabled = '1',
    String termsAccepted = '1',
    String? userId,

    /// One or two active ids to link, an **empty list to unlink every
    /// analyst**, or null to leave the current selection untouched. The
    /// backend validates the ids and fills the analyst and package ids itself.
    ///
    /// The empty case matters: a base [tradingSetupType] change no longer
    /// drops the analysts, so switching a process off the analyst setup has
    /// to say so explicitly.
    List<int>? analystSubscriptionIds,
  }) async {
    final effectiveUserId =
        userId ?? Common.userData.value?.payload?.id?.toString();
    if (effectiveUserId == null || effectiveUserId.isEmpty) {
      AppToast.showToast('User not authenticated');
      return false;
    }

    try {
      isUpdating.value = true;

      final fields = {
        'user_id': effectiveUserId,
        'process_id': processId,
        // An empty list sends an empty value on purpose — that is how the
        // backend is told to unlink the analysts.
        if (analystSubscriptionIds != null)
          'analyst_subscription_ids': analystSubscriptionIds.join(','),
        'trading_segment': tradingSegment.toLowerCase(),
        if (tradingSetupType != null) 'trading_setup_type': tradingSetupType,
        if (instrument != null) 'instrument': instrument,
        if (optionTradeType != null) 'option_trade_type': optionTradeType,
        'trading_capital': tradingCapital,
        'trades_per_day': tradesPerDay,
        'max_risk_percent': maxRiskPercent,
        'market_entry_time': marketEntryTime,
        'broking_app': brokingApp.toLowerCase(),
        'permission_overlay_enabled': permissionOverlayEnabled,
        'permission_usage_stats_enabled': permissionUsageStatsEnabled,
        'terms_accepted': termsAccepted,
      };

      final response = await _apiService.postFormData(
        ApiUrl.processEdit,
        fields,
      );

      if (response.isSuccess && response.data != null) {
        final dynamic raw = response.data;
        if (raw is Map<String, dynamic>) {
          final res = TradingProcessResponse.fromJson(raw);
          if (res.status == 'ok' && res.payload != null) {
            currentProcess.value = res.payload;
            ApiConfig.activeSetupType = res.payload!.tradingSetupType;
            AppToast.showToast('Process updated successfully!');
            return true;
          } else {
            AppToast.showToast(res.message ?? 'Failed to update process');
            return false;
          }
        }
      }

      AppToast.showToast(response.errorMessage ?? 'Failed to update process');
      return false;
    } catch (e) {
      debugPrint('[TradingProcessController] editProcess error: $e');
      AppToast.showToast('Error updating process');
      return false;
    } finally {
      isUpdating.value = false;
    }
  }

  /// Links one or two active analyst subscriptions to the process, leaving
  /// the rest of it untouched.
  ///
  /// The backend validates ownership, the two-analyst maximum and that the
  /// analysts differ, then fills the analyst and package ids itself — so
  /// `trading_setup_type` is deliberately not sent.
  Future<bool> updateAnalystSubscriptions(List<int> subscriptionIds) async {
    final effectiveUserId = Common.userData.value?.payload?.id?.toString();
    final processId = currentProcess.value?.id;

    if (effectiveUserId == null || effectiveUserId.isEmpty) {
      AppToast.showToast('User not authenticated');
      return false;
    }
    if (processId == null || processId.isEmpty) return false;
    // This path only ever links analysts the user just subscribed to, so an
    // empty list here means the subscription list failed to load rather than
    // an intent to unlink. Sending it would wipe a working selection; use
    // [editProcess] with an empty list to unlink deliberately.
    if (subscriptionIds.isEmpty) return false;

    try {
      isUpdating.value = true;
      final response = await _apiService.postFormData(ApiUrl.processEdit, {
        'user_id': effectiveUserId,
        'process_id': processId,
        'analyst_subscription_ids': subscriptionIds.join(','),
      });

      final raw = response.data;
      if (response.isSuccess && raw is Map<String, dynamic>) {
        final res = TradingProcessResponse.fromJson(raw);
        if (res.status == 'ok' && res.payload != null) {
          currentProcess.value = res.payload;
          ApiConfig.activeSetupType = res.payload!.tradingSetupType;
          return true;
        }
        AppToast.showToast(res.message ?? 'Failed to update your analysts');
        return false;
      }

      AppToast.showToast(
        response.errorMessage ?? 'Failed to update your analysts',
      );
      return false;
    } catch (e) {
      debugPrint('[TradingProcessController] updateAnalysts error: $e');
      AppToast.showToast('Error updating your analysts');
      return false;
    } finally {
      isUpdating.value = false;
    }
  }

  /// Updates only the selected broker without changing the rest of the process.
  Future<bool> updateBrokingApp(String brokingApp) async {
    final effectiveUserId = Common.userData.value?.payload?.id?.toString();
    final requestedApp = brokingApp.trim().toLowerCase();
    // Resolve through the shared catalogue so all 20 brokers are accepted,
    // legacy aliases (zerodha_kite, kite) still normalise to zerodha, and a
    // broker the backend adds later is not rejected by a stale allow-list.
    final normalizedApp =
        brokerForBrokingAppKey(requestedApp)?.brokingAppKey ??
        brokingAppKeyForName(requestedApp);

    if (effectiveUserId == null || effectiveUserId.isEmpty) {
      AppToast.showToast('User not authenticated');
      return false;
    }
    if (normalizedApp.isEmpty) {
      AppToast.showToast('Please select a trading app');
      return false;
    }

    try {
      isUpdating.value = true;
      final response = await _apiService.postFormData(
        ApiUrl.processUpdateBrokingApp,
        {'user_id': effectiveUserId, 'broking_app': normalizedApp},
      );

      if (!response.isSuccess) {
        AppToast.showToast(
          response.errorMessage ?? 'Failed to update trading app',
        );
        return false;
      }

      if (currentProcess.value != null &&
          currentProcess.value!.brokingApp != normalizedApp) {
        currentProcess.value = currentProcess.value!.copyWith(
          brokingApp: normalizedApp,
        );
      }
      AppToast.showToast('Trading app updated successfully');
      return true;
    } catch (e) {
      debugPrint('[TradingProcessController] updateBrokingApp error: $e');
      AppToast.showToast('Error updating trading app');
      return false;
    } finally {
      isUpdating.value = false;
    }
  }

  /// Activate Mind Control
  Future<bool> activateMindControl() async {
    final effectiveUserId = Common.userData.value?.payload?.id?.toString();
    if (effectiveUserId == null || effectiveUserId.isEmpty) {
      AppToast.showToast('User not authenticated');
      return false;
    }

    try {
      isUpdating.value = true;
      final response = await _apiService.postFormData(
        ApiUrl.mindControlActive,
        {'user_id': effectiveUserId, 'is_mind_controll_active': 'true'},
      );

      if (response.isSuccess) {
        if (currentProcess.value != null) {
          currentProcess.value = currentProcess.value!.copyWith(
            isMindControllActive: 1,
          );
        }
        AppToast.showToast('Mind Control activated successfully!');
        return true;
      }

      AppToast.showToast(
        response.errorMessage ?? 'Failed to activate mind control',
      );
      return false;
    } catch (e) {
      debugPrint('[TradingProcessController] activateMindControl error: $e');
      AppToast.showToast('Error activating mind control');
      return false;
    } finally {
      isUpdating.value = false;
    }
  }
}
