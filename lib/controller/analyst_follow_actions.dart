import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../services/analyst_service.dart';
import 'alert_controller.dart';

/// How a Follow / Unfollow tap ended, so the caller knows what to say.
@immutable
class AnalystFollowOutcome {
  /// The server changed the state and the lists were updated.
  const AnalystFollowOutcome.success({
    required this.isFollowing,
    required this.message,
  }) : ok = true;

  /// Nothing changed; [message] is safe to show the user.
  const AnalystFollowOutcome.failure(this.message)
    : ok = false,
      isFollowing = false;

  /// A call for this analyst is already in flight, so the tap was dropped.
  const AnalystFollowOutcome.busy()
    : ok = false,
      isFollowing = false,
      message = '';

  final bool ok;

  /// The state after the call, straight from the server payload.
  final bool isFollowing;

  /// Server copy on success, the error text on failure, empty when the tap
  /// was dropped. Show it when it is not empty.
  final String message;
}

/// Follow / unfollow behaviour shared by every controller that shows analyst
/// subscriptions.
///
/// Follow state is a server-side flag, never cached on the device: a tap
/// calls the endpoint and the response — not the tap — decides what the
/// button shows next.
mixin AnalystFollowActions on GetxController {
  /// The endpoints to call. Supplied by the host controller so tests can
  /// inject a fake.
  AnalystService get followService;

  /// Numeric application user id, or null when the session cannot provide it.
  int? get followUserId;

  /// Writes the new state into whatever subscription lists the host keeps.
  /// Called only after the server confirms the change.
  void onFollowStateChanged(int analystId, bool isFollowing);

  /// Analysts with a call in flight, so only that row spins.
  final followBusyAnalystIds = <int>{}.obs;

  /// `RxSet.contains` reads through the observable, so an `Obx` around the
  /// list picks the spinner up as soon as a call starts.
  bool isFollowBusy(int analystId) => followBusyAnalystIds.contains(analystId);

  /// Follows or unfollows [analystId]. [follow] is the state the user asked
  /// for, not the current one.
  Future<AnalystFollowOutcome> setFollowing({
    required int analystId,
    required bool follow,
  }) async {
    if (isFollowBusy(analystId)) return const AnalystFollowOutcome.busy();

    final id = followUserId;
    if (id == null) {
      return const AnalystFollowOutcome.failure(
        'Please sign in again to manage your analysts.',
      );
    }

    followBusyAnalystIds.add(analystId);
    try {
      final result = follow
          ? await followService.follow(userId: id, analystId: analystId)
          : await followService.unfollow(userId: id, analystId: analystId);

      if (!result.ok) return AnalystFollowOutcome.failure(result.message);

      final state = result.data!;
      onFollowStateChanged(analystId, state.isFollowing);
      _refreshAlerts(id);

      return AnalystFollowOutcome.success(
        isFollowing: state.isFollowing,
        message: state.message.isNotEmpty
            ? state.message
            : (state.isFollowing
                  ? 'Following again. New trade signals are enabled.'
                  : 'Unfollowed. Trade delivery has stopped; your '
                        'subscription stays active.'),
      );
    } finally {
      followBusyAnalystIds.remove(analystId);
    }
  }

  /// Unfollowing closes that analyst's open alerts, confirmations and
  /// watchlist automation server side, and following again does not bring
  /// them back — so the alerts held in memory are stale either way and the
  /// screens showing them would offer actions the backend now rejects.
  ///
  /// Fire and forget: the button has already done its job.
  void _refreshAlerts(int userId) {
    if (!Get.isRegistered<AlertController>()) return;
    unawaited(Get.find<AlertController>().fetchUserAlerts(userId.toString()));
  }
}
