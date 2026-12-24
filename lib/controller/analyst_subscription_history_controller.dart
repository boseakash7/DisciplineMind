import 'package:get/get.dart';

import '../model/analyst_models.dart';
import '../services/analyst_service.dart';
import 'analyst_follow_actions.dart';
import 'analyst_subscription_controller.dart';

/// Loads the user's analyst subscription history for the More section.
///
/// The history rows carry only the analyst's name, so the analyst list is
/// fetched alongside them to recover each portrait and SEBI badge.
class AnalystSubscriptionHistoryController extends GetxController
    with AnalystFollowActions {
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
  AnalystService get followService => _service;

  @override
  int? get followUserId => int.tryParse(userId.trim());

  @override
  void onInit() {
    super.onInit();
    load();
  }

  /// Mirrors the confirmed follow state onto every row for that analyst —
  /// the history can hold a `replaced` row for the same analyst, and the
  /// flag belongs to the analyst, not to one subscription.
  @override
  void onFollowStateChanged(int analystId, bool isFollowing) {
    for (var i = 0; i < subscriptions.length; i++) {
      final item = subscriptions[i];
      if (item.analystId == analystId && item.isFollowing != isFollowing) {
        subscriptions[i] = item.copyWith(isFollowing: isFollowing);
      }
    }
  }

  /// Analyst behind a history row, when the directory knows them.
  Analyst? analystFor(AnalystSubscription subscription) =>
      _analystsById[subscription.analystId];

  int get activeCount => subscriptions.where((item) => item.isActive).length;

  /// Ids to link to the trading process, newest first and capped at two.
  List<int> get activeSubscriptionIds => [
    for (final item in subscriptions)
      if (item.isActive && !item.mitcPending) item.id,
  ].take(AnalystSubscriptionController.maxActiveSubscriptions).toList();

  /// The backend allows two analysts at a time.
  bool get canSubscribeToMore =>
      activeCount < AnalystSubscriptionController.maxActiveSubscriptions;

  /// Whether another month can be bought from this row: the latest one of an
  /// analyst who is still listed, once it has ended.
  bool canRenew(AnalystSubscription subscription) =>
      canSubscribeToMore &&
      analystFor(subscription) != null &&
      !subscription.isActive &&
      subscriptions
              .firstWhere((item) => item.analystId == subscription.analystId)
              .id ==
          subscription.id;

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
