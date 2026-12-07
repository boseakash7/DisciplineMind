import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controller/analyst_subscription_controller.dart';
import '../../../model/analyst_models.dart';
import '../../widgets/app_toast.dart';
import '../widgets/setup_step_header.dart';
import 'analyst_theme.dart';
import 'views/ai_token_credited_view.dart';
import 'views/ai_token_store_view.dart';
import 'views/analyst_profile_view.dart';
import 'views/analyst_selection_view.dart';
import 'views/subscription_activated_view.dart';
import 'views/subscription_review_view.dart';
import 'widgets/insufficient_tokens_dialog.dart';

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
  });

  final AnalystSubscriptionController controller;

  /// Position in the setup flow, or null when the journey runs on its own
  /// from "Add Another Analyst" and shows no step counter.
  final int? stepIndex;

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
          );
  }

  // ----------------------------------------------------------------- actions

  void _onSelectAnalyst(Analyst analyst) {
    final rejected = _controller.selectAnalyst(analyst);
    if (rejected != null) AppToast.showToast(rejected);
  }

  Future<void> _onSelectionNext() async {
    final analyst = _controller.selectedAnalyst.value;
    if (analyst == null) {
      AppToast.showToast('Please select an analyst to continue');
      return;
    }
    if (_controller.isSubscribedTo(analyst)) {
      widget.onCompleted();
      return;
    }
    await _controller.openProfile();
  }

  void _onProfileSubscribe() {
    final analyst = _controller.selectedAnalyst.value;
    if (analyst != null && _controller.isSubscribedTo(analyst)) {
      widget.onCompleted();
      return;
    }
    if (_controller.selectedPackage.value == null) {
      AppToast.showToast('Please choose a subscription package');
      return;
    }
    _controller.openFeeReview();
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
      _controller.openTokenStore();
      return;
    }

    final error = await _controller.confirmSubscription();
    if (error != null) AppToast.showToast(error);
  }

  Future<void> _onPayForTokens() async {
    if (_controller.isProcessingPayment.value) return;
    await _controller.purchaseSelectedTokenPack();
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
      case AnalystSubscriptionStage.selection:
        return AnalystSelectionView(
          step: _step,
          analysts: _controller.analysts,
          selectedAnalyst: analyst,
          subscribedAnalystIds: _controller.subscribedAnalystIds,
          isLoading: _controller.isLoadingAnalysts.value,
          errorMessage: _controller.analystsError.value,
          onRetry: _controller.loadAnalysts,
          onSelect: _onSelectAnalyst,
          onViewProfile: _controller.openProfile,
          onNext: _onSelectionNext,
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
          onPurchaseTokens: _controller.openTokenStore,
          onConfirm: _onReviewConfirm,
          onBack: widget.onBack,
        );

      case AnalystSubscriptionStage.tokenStore:
        return AiTokenStoreView(
          step: _step,
          packs: _controller.tokenPacks,
          selectedPack: _controller.selectedTokenPack.value,
          tokenBalance: _controller.tokenBalance.value,
          isProcessing: _controller.isProcessingPayment.value,
          onSelect: _controller.selectTokenPack,
          onPay: _onPayForTokens,
          onBack: widget.onBack,
        );

      case AnalystSubscriptionStage.tokensCredited:
        return AiTokenCreditedView(
          step: _step,
          creditedTokens: _controller.lastCreditedTokens.value,
          tokenBalance: _controller.tokenBalance.value,
          onContinue: _controller.returnToFeeReview,
          onBack: widget.onBack,
        );

      case AnalystSubscriptionStage.activated:
        if (subscription == null) return const SizedBox.shrink();
        return SubscriptionActivatedView(
          step: _step,
          subscription: subscription,
          analystName:
              analyst?.name ?? subscription.analystName ?? 'your analyst',
          activeCount: _controller.activeSubscriptions.length,
          onContinue: widget.onCompleted,
          onAddAnother: _controller.canSubscribeToMore
              ? _controller.showDirectory
              : null,
          onBack: widget.onBack,
        );
    }
  }
}
