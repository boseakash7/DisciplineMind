import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controller/analyst_subscription_controller.dart';
import '../../../controller/analyst_subscription_history_controller.dart';
import '../../../controller/trading_process_controller.dart';
import '../../../model/analyst_models.dart';
import '../../../model/trading_process_model.dart';
import '../../../services/analyst_service.dart';
import '../../../services/dmt_user_levels_summary_service.dart';
import '../../widgets/app_toast.dart';
import '../alert_main.dart';
import 'add_analyst_subscription_screen.dart';
import 'analyst_theme.dart';
import 'widgets/analyst_state_views.dart';
import 'widgets/subscription_history_card.dart';
import 'widgets/subscriptions_header.dart';
import 'widgets/unfollow_analyst_dialog.dart';

/// "My Analyst Subscriptions" — the user's subscription history, opened from
/// the More section.
class AnalystSubscriptionsScreen extends StatefulWidget {
  const AnalystSubscriptionsScreen({
    super.key,
    required this.userId,
    this.userName,
    this.service,
  });

  final String userId;

  /// Greeted at the top of the screen when it is known.
  final String? userName;

  /// Overridden in tests; the live endpoints are used otherwise.
  final AnalystService? service;

  @override
  State<AnalystSubscriptionsScreen> createState() =>
      _AnalystSubscriptionsScreenState();
}

class _AnalystSubscriptionsScreenState
    extends State<AnalystSubscriptionsScreen> {
  late final String _tag = 'history_${widget.userId}';

  late final AnalystSubscriptionHistoryController _controller = Get.put(
    AnalystSubscriptionHistoryController(
      userId: widget.userId,
      service: widget.service,
    ),
    tag: _tag,
  );

  @override
  void dispose() {
    Get.delete<AnalystSubscriptionHistoryController>(tag: _tag, force: true);
    super.dispose();
  }

  /// With [renewAnalystId], buys another month of that analyst.
  Future<void> _addAnotherAnalyst({int? renewAnalystId}) async {
    final subscribed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddAnalystSubscriptionScreen(
          userId: widget.userId,
          service: widget.service,
          renewAnalystId: renewAnalystId,
        ),
      ),
    );
    if (subscribed != true) return;

    await _controller.load();
    await _linkAnalystsToProcess();
  }

  /// Keeps the trading process pointed at the analysts the user follows.
  /// Without this the new subscription exists but the process still runs on
  /// the old one.
  Future<void> _linkAnalystsToProcess() async {
    if (!Get.isRegistered<TradingProcessController>()) return;

    final process = Get.find<TradingProcessController>();
    if (process.currentProcess.value == null) await process.fetchProcess();
    if (process.currentProcess.value == null) return;

    final updated = await process.updateAnalystSubscriptions(
      _controller.activeSubscriptionIds,
    );
    if (updated) AppToast.showToast('Your trading process now follows them');
  }

  /// Follows or unfollows the analyst behind [subscription]. Unfollowing is
  /// confirmed first because it closes that analyst's pending trades; the
  /// card itself stays, since the subscription is untouched either way.
  Future<void> _toggleFollow(AnalystSubscription subscription) async {
    final follow = !subscription.isFollowing;
    final name =
        _controller.analystFor(subscription)?.name ??
        subscription.analystName ??
        'this analyst';

    if (!follow) {
      final confirmed = await UnfollowAnalystDialog.show(
        context,
        analystName: name,
      );
      if (!confirmed || !mounted) return;
    }

    final outcome = await _controller.setFollowing(
      analystId: subscription.analystId,
      follow: follow,
    );
    if (outcome.message.isNotEmpty) AppToast.showToast(outcome.message);
  }

  void _openAlerts() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AlertsMainScreen()),
    );
  }

  /// Headline tiles from the design, each shown only when its value is real.
  List<Widget> _statCards() {
    final cards = <Widget>[];

    final score = Get.isRegistered<DmtUserLevelsSummaryService>()
        ? Get.find<DmtUserLevelsSummaryService>()
              .summaryPayload
              .value
              ?.currentScore
        : null;
    if (score != null && score > 0) {
      cards.add(SubscriptionStatCard.score(score));
    }

    final process = Get.isRegistered<TradingProcessController>()
        ? Get.find<TradingProcessController>().currentProcess.value
        : null;
    if (process != null) {
      cards.add(SubscriptionStatCard.mode(_modeLabel(process)));
    }

    return cards;
  }

  /// The tiles laid out side by side, or nothing when neither is available.
  List<Widget> _statRow() {
    final cards = _statCards();
    if (cards.isEmpty) return const [];

    return [
      const SizedBox(height: 16),
      Row(
        children: [
          for (final card in cards) ...[
            if (card != cards.first) const SizedBox(width: 12),
            Expanded(child: card),
          ],
        ],
      ),
    ];
  }

  static String _modeLabel(TradingProcessData process) {
    if (process.followsAnalyst) return 'Analyst';
    return process.tradingSetupType == 'own_setup' ? 'Own Setup' : 'Zeno AI';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AnalystTheme.surface,
      appBar: AppBar(
        backgroundColor: AnalystTheme.surface,
        surfaceTintColor: AnalystTheme.surface,
        elevation: 0,
        toolbarHeight: 56,
        titleSpacing: 0,
        iconTheme: const IconThemeData(color: AnalystTheme.ink),
        title: ZenoAiHeader(onNotifications: _openAlerts),
      ),
      body: SafeArea(
        top: false,
        child: DefaultTextStyle.merge(
          style: const TextStyle(
            fontFamily: AnalystTheme.fontFamily,
            color: AnalystTheme.ink,
          ),
          child: Obx(() {
            if (_controller.isLoading.value &&
                _controller.subscriptions.isEmpty) {
              return const AnalystLoadingView(
                message: 'Loading your subscriptions…',
              );
            }

            if (_controller.errorMessage.isNotEmpty) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                child: AnalystErrorView(
                  message: _controller.errorMessage.value,
                  onRetry: _controller.load,
                ),
              );
            }

            return RefreshIndicator(
              color: AnalystTheme.purple,
              onRefresh: _controller.load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  _Greeting(name: widget.userName),
                  ..._statRow(),
                  const SizedBox(height: 20),
                  Text(
                    'My Analyst Subscriptions',
                    style: AnalystTheme.screenTitle.copyWith(fontSize: 17),
                  ),
                  const SizedBox(height: 12),
                  if (_controller.subscriptions.isEmpty)
                    const _EmptyHistory()
                  else
                    for (final subscription in _controller.subscriptions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: SubscriptionHistoryCard(
                          subscription: subscription,
                          analyst: _controller.analystFor(subscription),
                          isFollowBusy: _controller.isFollowBusy(
                            subscription.analystId,
                          ),
                          onToggleFollow: () => _toggleFollow(subscription),
                          onRenew: _controller.canRenew(subscription)
                              ? () => _addAnotherAnalyst(
                                  renewAnalystId: subscription.analystId,
                                )
                              : null,
                        ),
                      ),
                  SizedBox(height: _controller.subscriptions.isEmpty ? 16 : 4),
                  if (_controller.canSubscribeToMore)
                    AddAnalystButton(
                      onTap: _addAnotherAnalyst,
                      label: _controller.subscriptions.isEmpty
                          ? 'Add Analyst'
                          : 'Add Another Analyst',
                    )
                  else
                    const _LimitReachedNote(),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// The `Hi <name>,` line from the design, with the screen's purpose
/// underneath it.
class _Greeting extends StatelessWidget {
  const _Greeting({this.name});

  final String? name;

  @override
  Widget build(BuildContext context) {
    final first = (name ?? '').trim().split(RegExp(r'\s+')).first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          first.isEmpty ? 'Hi there,' : 'Hi $first,',
          style: AnalystTheme.screenTitle.copyWith(fontSize: 21),
        ),
        const SizedBox(height: 5),
        Text(
          'Manage your SEBI-Registered Research Analyst subscriptions.',
          style: AnalystTheme.screenSubtitle.copyWith(height: 1.4),
        ),
      ],
    );
  }
}

/// Shown instead of the add button once both analyst slots are taken.
class _LimitReachedNote extends StatelessWidget {
  const _LimitReachedNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: AnalystTheme.surfaceStat,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 19,
            color: AnalystTheme.purple,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You are following the maximum of '
              '${AnalystSubscriptionController.maxActiveSubscriptions} '
              'analysts.',
              style: AnalystTheme.screenSubtitle.copyWith(fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
        border: Border.all(color: AnalystTheme.border),
      ),
      child: Column(
        children: [
          Container(
            width: 70,
            height: 70,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AnalystTheme.halo,
            ),
            child: const Icon(
              Icons.workspace_premium_outlined,
              size: 32,
              color: AnalystTheme.purple,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'No Subscriptions Yet',
            style: AnalystTheme.screenTitle.copyWith(fontSize: 17),
          ),
          const SizedBox(height: 7),
          Text(
            'Subscribe to a SEBI-registered analyst to see it here with its '
            'validity and status.',
            textAlign: TextAlign.center,
            style: AnalystTheme.screenSubtitle.copyWith(height: 1.45),
          ),
        ],
      ),
    );
  }
}
