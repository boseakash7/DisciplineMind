import 'package:get/get.dart';

import '../model/analyst_models.dart';
import '../services/analyst_service.dart';
import 'analyst_subscription_controller.dart';

/// Loads the user's analyst subscription history for the More section.
///
/// The history rows carry only the analyst's name, so the analyst list is
/// fetched alongside them to recover each portrait and SEBI badge.
class AnalystSubscriptionHistoryController extends GetxController {
  AnalystSubscriptionHistoryController({
    required this.userId,
    AnalystService? service,
  }) : _service = service ?? AnalystService();

  final String userId;
  final AnalystService _service;

  final subscriptions = <AnalystSubscription>[].obs;
  final isLoading = false.obs;
  final errorMessage = ''.obs;

  final _analystsById = <int, Analyst>{}.obs;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  /// Analyst behind a history row, when the directory knows them.
  Analyst? analystFor(AnalystSubscription subscription) =>
      _analystsById[subscription.analystId];

  int get activeCount => subscriptions.where((item) => item.isActive).length;

  /// Ids to link to the trading process, newest first and capped at two.
  List<int> get activeSubscriptionIds => [
    for (final item in subscriptions)
      if (item.isActive) item.id,
  ].take(AnalystSubscriptionController.maxActiveSubscriptions).toList();

  /// The backend allows two analysts at a time.
  bool get canSubscribeToMore =>
      activeCount < AnalystSubscriptionController.maxActiveSubscriptions;

  Future<void> load() async {
    final id = int.tryParse(userId.trim());
    if (id == null) {
      errorMessage.value = 'Please sign in again to see your subscriptions.';
      return;
    }

    isLoading.value = true;
    errorMessage.value = '';
    try {
      final historyRequest = _service.fetchSubscriptions(id);
      final directoryRequest = _service.fetchAnalysts();

      final history = await historyRequest;
      if (!history.ok) {
        errorMessage.value = history.message;
        return;
      }
      subscriptions.assignAll(history.data ?? const <AnalystSubscription>[]);

      // A failed directory only costs the portraits, so it is not an error.
      final directory = await directoryRequest;
      if (directory.ok) {
        _analystsById.assignAll({
          for (final analyst in directory.data ?? const <Analyst>[])
            analyst.id: analyst,
        });
      }
    } finally {
      isLoading.value = false;
    }
  }
}
