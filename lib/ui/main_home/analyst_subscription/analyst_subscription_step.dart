import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controller/analyst_subscription_controller.dart';
import '../../../model/analyst_models.dart';
import '../../credits/buy_credits_screen.dart';
import '../../widgets/app_toast.dart';
import '../widgets/setup_step_header.dart';
import 'analyst_theme.dart';
import 'views/analyst_discovery.dart';
import 'views/analyst_terms_view.dart';
import 'views/analyst_profile_view.dart';
import 'views/analyst_selection_view.dart';
import 'views/subscription_activated_view.dart';
import 'views/subscription_review_view.dart';
import 'widgets/insufficient_tokens_dialog.dart';
import 'widgets/unfollow_analyst_dialog.dart';

/// "Choose Your Analyst" step of the trading process setup.
///
/// Hosts the whole subscription journey — directory, profile, fee review,
/// AI Token top-up and activation — as sub-steps of a single setup step.
/// [onCompleted] fires once the user holds an active subscription.
class AnalystSubscriptionStep extends StatefulWidget {
  const AnalystSubscriptionStep({
    super.key,
    required this.controller,
    required this.stepIndex,
    required this.onBack,
    required this.onCompleted,
    this.stepTotal = SetupFlowStep.totalSteps,
  });

  final AnalystSubscriptionController controller;

  /// Position in the setup flow, or null when the journey runs on its own
  /// from "Add Another Analyst" and shows no step counter.
  final int? stepIndex;

  /// Steps the host flow shows in total, hidden ones excluded.
  final int stepTotal;

  /// Routed through the host flow so one back action serves the whole step.
  final VoidCallback onBack;
  final VoidCallback onCompleted;

  @override
  State<AnalystSubscriptionStep> createState() =>
      _AnalystSubscriptionStepState();
}

class _AnalystSubscriptionStepState extends State<AnalystSubscriptionStep> {
  AnalystSubscriptionController get _controller => widget.controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The coin appears on several sub-steps; warm it so it never pops in.
    precacheImage(const AssetImage(AnalystTheme.coinAsset), context);
  }

  SetupFlowStep? get _step {
    final index = widget.stepIndex;
    return index == null
        ? null
        : SetupFlowStep(
            index,
            subStep: _controller.subStep,
            subStepCount: AnalystSubscriptionController.subStepCount,
            total: widget.stepTotal,
          );
  }

  // ----------------------------------------------------------------- actions

  /// Tapping a card opens that analyst's profile, which is where the
  /// subscription — or, when it is already held, "Next" — lives.
  Future<void> _onOpenAnalyst(Analyst analyst) async {
    final rejected = _controller.selectAnalyst(analyst);
    if (rejected != null) {
      AppToast.showToast(rejected);
      return;
    }
    await _controller.openProfile();
  }

  Future<void> _onProfileSubscribe() async {
    final analyst = _controller.selectedAnalyst.value;
    if (analyst != null && _controller.isSubscribedTo(analyst)) {
      widget.onCompleted();
      return;
    }
    if (_controller.selectedPackage.value == null) {
      AppToast.showToast('Please choose a subscription package');
      return;
    }
    await _controller.openFeeReview();
  }

  Future<void> _onReviewConfirm() async {
    if (_controller.isProcessingPayment.value) return;

    if (!_controller.hasEnoughTokens) {
      final purchase = await InsufficientTokensDialog.show(
        context,
        balance: _controller.tokenBalance.value,
        requiredTokens: _controller.platformFeeTokens,
      );
      if (!mounted || !purchase) return;
      await _openTokenPurchase();
      return;
    }

    _controller.stage.value = AnalystSubscriptionStage.terms;
  }

  Future<void> _onAcceptTerms() async {
    if (_controller.stage.value != AnalystSubscriptionStage.terms ||
        _controller.isProcessingPayment.value) {
      return;
    }
    if (!_controller.hasEnoughTokens) {
      _controller.stepBack();
      await _onReviewConfirm();
      return;
    }
    final error = await _controller.confirmSubscription();
    if (error != null) {
      _controller.stepBack();
      AppToast.showToast(error);
    }
  }

  /// AI Tokens are the coins of the live wallet, so the top-up runs through
  /// the same Buy AI Credits checkout the home and chat headers open.
  Future<void> _openTokenPurchase() async {
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => const BuyCreditsScreen()));
    if (!mounted) return;

    final shortfallBefore = _controller.tokenShortfall;
    await _controller.refreshTokenBalance();
    if (!mounted || shortfallBefore == 0) return;

    if (_controller.hasEnoughTokens) {
      AppToast.showToast(
        'AI Tokens added. You can confirm your subscription now.',
      );
    }
  }

  /// Delivery toggle on the profile of an analyst the user already follows.
  /// Unfollowing is confirmed first because it closes that analyst's pending
  /// trades; the subscription is untouched either way.
  Future<void> _onToggleFollow(Analyst analyst) async {
    final follow = !_controller.isFollowing(analyst);

    if (!follow) {
      final confirmed = await UnfollowAnalystDialog.show(
        context,
        analystName: analyst.name,
      );
      if (!confirmed || !mounted) return;
    }

    final outcome = await _controller.setFollowing(
      analystId: analyst.id,
      follow: follow,
    );
    if (outcome.message.isNotEmpty) AppToast.showToast(outcome.message);
  }

  Future<void> _onRetryDetails() async {
    final analyst = _controller.selectedAnalyst.value;
    if (analyst != null) await _controller.loadDetails(analyst.id);
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(
          key: ValueKey(_controller.stage.value),
          child: _stageView(),
        ),
      );
    });
  }

  Widget _stageView() {
    final analyst = _controller.selectedAnalyst.value;
    final package = _controller.selectedPackage.value;
    final subscription = _controller.justActivated.value;

    switch (_controller.stage.value) {
      case AnalystSubscriptionStage.discovery:
        return AnalystDiscoveryView(
          step: _step,
          onBack: widget.onBack,
          searchSelected: _controller.searchSelected.value,
          onSelect: (search) => _controller.searchSelected.value = search,
          onNext: _controller.openDirectoryOrSearch,
        );
      case AnalystSubscriptionStage.search:
        return AnalystSearchView(
          step: _step,
          onBack: widget.onBack,
          initialQuery: _controller.searchQuery,
          onSearch: _controller.search,
        );
      case AnalystSubscriptionStage.terms:
        if (analyst == null) return const SizedBox.shrink();
        return AnalystTermsView(
          step: _step,
          onBack: widget.onBack,
          analyst: analyst,
          pdfUrl:
              analyst.mitcUrl ??
              _controller.analysts
                  .firstWhereOrNull((item) => item.id == analyst.id)
                  ?.mitcUrl,
          busy: _controller.isProcessingPayment.value,
          onAccept: _onAcceptTerms,
        );
      case AnalystSubscriptionStage.results:
      case AnalystSubscriptionStage.selection:
        final isSearch =
            _controller.stage.value == AnalystSubscriptionStage.results;
        return AnalystSelectionView(
          step: _step,
          isSearch: isSearch,
          analysts: isSearch ? _controller.searchResults : _controller.analysts,
          subscribedAnalystIds: _controller.subscribedAnalystIds,
          pausedAnalystIds: _controller.pausedAnalystIds,
          subscriptionLimit: _controller.subscriptionLimit,
          isLoading: _controller.isLoadingAnalysts.value,
          errorMessage: _controller.analystsError.value,
          onRetry: _controller.loadAnalysts,
          onOpenAnalyst: _onOpenAnalyst,
          onBack: widget.onBack,
        );

      case AnalystSubscriptionStage.profile:
        if (analyst == null) return const SizedBox.shrink();
        return AnalystProfileView(
          step: _step,
          analyst: analyst,
          packages:
              _controller.analystDetails.value?.packages ??
              const <AnalystPackage>[],
          selectedPackage: package,
          isLoading: _controller.isLoadingDetails.value,
          errorMessage: _controller.detailsError.value,
          alreadySubscribed: _controller.isSubscribedTo(analyst),
          isFollowing: _controller.isFollowing(analyst),
          isFollowBusy: _controller.isFollowBusy(analyst.id),
          onToggleFollow: () => _onToggleFollow(analyst),
          onRetry: _onRetryDetails,
          onSelectPackage: _controller.selectPackage,
          onSubscribe: _onProfileSubscribe,
          onBack: widget.onBack,
        );

      case AnalystSubscriptionStage.feeReview:
        if (analyst == null || package == null) {
          return const SizedBox.shrink();
        }
        return SubscriptionReviewView(
          step: _step,
          analyst: analyst,
          package: package,
          tokenBalance: _controller.tokenBalance.value,
          hasEnoughTokens: _controller.hasEnoughTokens,
          isProcessing: _controller.isProcessingPayment.value,
          onPurchaseTokens: _openTokenPurchase,
          onConfirm: _onReviewConfirm,
          onBack: widget.onBack,
        );

      case AnalystSubscriptionStage.activated:
        if (subscription == null) return const SizedBox.shrink();
        return SubscriptionActivatedView(
          step: _step,
          subscription: subscription,
          analyst: analyst,
          package: package,
          analystName:
              analyst?.name ?? subscription.analystName ?? 'your analyst',
          // The setup flow stops at one analyst; the second is added later
          // from My Analyst Subscriptions.
          canAddLater: _controller.canSubscribeToMoreLater,
          onContinue: widget.onCompleted,
          onAddAnother: _controller.canSubscribeToMore
              ? _controller.openDiscovery
              : null,
          onBack: widget.onBack,
        );
    }
  }
}
