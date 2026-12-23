import 'package:flutter/material.dart';

import '../../../../controller/analyst_subscription_controller.dart';
import '../../../../model/analyst_models.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../analyst_theme.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/analyst_card.dart';
import '../widgets/analyst_entrance.dart';
import '../widgets/analyst_state_views.dart';

/// Step 4 — the analyst directory. Tapping a card opens that analyst's
/// profile, which is where the subscription is taken.
class AnalystSelectionView extends StatelessWidget {
  const AnalystSelectionView({
    super.key,
    required this.step,
    required this.analysts,
    this.isSearch = false,
    required this.subscribedAnalystIds,
    required this.subscriptionLimit,
    this.pausedAnalystIds = const <int>{},
    required this.isLoading,
    required this.errorMessage,
    required this.onRetry,
    required this.onOpenAnalyst,
    required this.onBack,
  });

  final SetupFlowStep? step;
  final List<Analyst> analysts;
  final bool isSearch;
  final Set<int> subscribedAnalystIds;

  /// Subscribed analysts the user has unfollowed, so their rows say that
  /// nothing is being delivered.
  final Set<int> pausedAnalystIds;

  /// Analysts this journey may end with — 1 while the trading process is
  /// being set up, the full limit from My Analyst Subscriptions.
  final int subscriptionLimit;

  final bool isLoading;
  final String errorMessage;
  final VoidCallback onRetry;
  final ValueChanged<Analyst> onOpenAnalyst;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final hasAnalysts = analysts.isNotEmpty;
    final noMatches =
        isSearch && !isLoading && !hasAnalysts && errorMessage.isEmpty;
    // Every slot is taken, so the analysts the user does not follow are
    // greyed out until one is dropped or another is added from settings.
    final slotsFull = subscribedAnalystIds.length >= subscriptionLimit;

    return AnalystStepScaffold(
      step: step,
      onBack: onBack,
      title: isSearch ? 'Search Result' : 'Choose Your Analyst',
      subtitle: isSearch
          ? null
          : 'Explore SEBI-registered analysts and find the one that '
                'matches your style.',
      // The cards are the call to action here; the profile carries the
      // Subscribe and Next buttons.
      footer: noMatches
          ? AnalystPrimaryButton(label: 'Search Again', onTap: onBack)
          : const SizedBox.shrink(),
      children: [
        if (isLoading && !hasAnalysts)
          const AnalystLoadingView(message: 'Loading analysts…')
        else if (noMatches)
          const Text(
            'No analyst found. Check the name or SEBI registration number.',
            style: AnalystTheme.screenSubtitle,
          )
        else if (!hasAnalysts)
          AnalystErrorView(
            message: errorMessage.isEmpty
                ? 'No analysts are available right now.'
                : errorMessage,
            onRetry: onRetry,
          )
        else ...[
          if (!isSearch) ...[
            AnalystEntrance(
              index: 0,
              child: _SebiAssurance(subscriptionLimit: subscriptionLimit),
            ),
            const SizedBox(height: 14),
            AnalystEntrance(
              index: 1,
              child: _ListHeader(count: analysts.length),
            ),
            const SizedBox(height: 10),
          ],
          for (var i = 0; i < analysts.length; i++)
            AnalystEntrance(
              index: isSearch ? i : i + 2,
              child: AnalystCard(
                analyst: analysts[i],
                subscribed: subscribedAnalystIds.contains(analysts[i].id),
                paused: pausedAnalystIds.contains(analysts[i].id),
                disabled:
                    slotsFull && !subscribedAnalystIds.contains(analysts[i].id),
                onTap: () => onOpenAnalyst(analysts[i]),
              ),
            ),
          if (!isSearch)
            AnalystEntrance(
              index: analysts.length + 2,
              child: _ListFooterHint(
                slotsFull: slotsFull,
                subscriptionLimit: subscriptionLimit,
              ),
            ),
        ],
      ],
    );
  }
}

/// Trust strip above the list — the reason this step exists.
class _SebiAssurance extends StatelessWidget {
  const _SebiAssurance({required this.subscriptionLimit});

  final int subscriptionLimit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: AnalystTheme.surfaceStat,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: AnalystTheme.primaryGradient,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.verified_user_rounded,
              size: 19,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Every analyst is SEBI-registered',
                  style: AnalystTheme.label.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subscriptionLimit == 1
                      ? 'Pick one analyst to start with. A second can be '
                            'added later from My Analyst Subscriptions.'
                      : 'Follow up to '
                            '${AnalystSubscriptionController.maxActiveSubscriptions} '
                            'at a time and switch whenever you want.',
                  style: AnalystTheme.caption.copyWith(height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "N Analysts Available" above the list.
class _ListHeader extends StatelessWidget {
  const _ListHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        count == 1 ? '1 Analyst Available' : '$count Analysts Available',
        style: AnalystTheme.cardTitle.copyWith(fontSize: 14.5),
      ),
    );
  }
}

/// Closes the list, and says why the other analysts are greyed out once
/// every slot is taken.
class _ListFooterHint extends StatelessWidget {
  const _ListFooterHint({
    required this.slotsFull,
    required this.subscriptionLimit,
  });

  final bool slotsFull;
  final int subscriptionLimit;

  String get _message {
    if (!slotsFull) {
      return 'Tap an analyst to see packages, research focus and track '
          'record before you subscribe.';
    }
    return subscriptionLimit == 1
        ? 'You are following one analyst. The others open again once you '
              'add a second from My Analyst Subscriptions.'
        : 'You are following the maximum of $subscriptionLimit analysts, '
              'so the others are closed for now.';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.info_outline_rounded,
          size: 15,
          color: AnalystTheme.muted,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            _message,
            style: AnalystTheme.caption.copyWith(height: 1.35),
          ),
        ),
      ],
    );
  }
}
