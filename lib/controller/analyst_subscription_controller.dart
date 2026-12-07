import 'package:get/get.dart';

import '../model/analyst_models.dart';
import '../services/ai_token_catalog.dart';
import '../services/analyst_service.dart';
import 'credits_controller.dart';

/// Screens of the analyst step, in the order the user walks through them.
enum AnalystSubscriptionStage {
  /// Pick an analyst from the directory.
  selection,

  /// Full analyst profile with the subscribe call to action.
  profile,

  /// Advisory fee + platform fee breakdown before activating.
  feeReview,

  /// AI Token packs, shown when the wallet cannot cover the platform fee.
  tokenStore,

  /// Confirmation that the purchased tokens landed in the wallet.
  tokensCredited,

  /// Subscription activated.
  activated,
}

/// Drives the "Choose Your Analyst" step of the trading process setup:
/// the analyst directory, the profile, the fee review, the AI Token top-up
/// and activation.
///
/// Analysts, packages and subscriptions come from the analyst endpoints and
/// nothing is cached on the device. The AI Token wallet has no endpoints
/// yet, so it lives in memory for the session and the top-up is simulated —
/// see [_payDummy] and [_creditTokens].
class AnalystSubscriptionController extends GetxController {
  AnalystSubscriptionController({required this.userId, AnalystService? service})
    : _service = service ?? AnalystService();

  /// Application user id, as carried by the setup flow.
  final String userId;

  final AnalystService _service;

  /// The backend keeps at most two active analyst subscriptions per user.
  static const int maxActiveSubscriptions = 2;

  /// Starting wallet balance for users who have never bought tokens.
  static const int _openingTokenBalance = 180;

  static const Duration _simulatedPaymentDuration = Duration(
    milliseconds: 1400,
  );

  static const int subStepCount = 6;

  // ------------------------------------------------------------- directory

  final analysts = <Analyst>[].obs;
  final isLoadingAnalysts = false.obs;
  final analystsError = ''.obs;

  // --------------------------------------------------------------- profile

  final selectedAnalyst = Rxn<Analyst>();
  final analystDetails = Rxn<AnalystDetails>();
  final selectedPackage = Rxn<AnalystPackage>();
  final isLoadingDetails = false.obs;
  final detailsError = ''.obs;

  // ---------------------------------------------------------- subscription

  /// The user's active subscriptions, at most [maxActiveSubscriptions].
  final activeSubscriptions = <AnalystSubscription>[].obs;

  /// The subscription activated in this visit, shown on the success screen.
  final justActivated = Rxn<AnalystSubscription>();

  final isProcessingPayment = false.obs;

  // ----------------------------------------------------------- token wallet

  List<AiTokenPack> get tokenPacks => AiTokenCatalog.packs;

  final tokenBalance = 0.obs;
  final selectedTokenPack = Rxn<AiTokenPack>();

  /// Tokens credited during this visit, shown on the "Tokens Added" screen.
  final lastCreditedTokens = 0.obs;

  // ------------------------------------------------------------------ stage

  final stage = AnalystSubscriptionStage.selection.obs;

  /// Tracks whether the fee review is being shown again after a top-up,
  /// which is what separates sub-step 4.2 from 4.5.
  final _hasToppedUp = false.obs;

  int? get _numericUserId => int.tryParse(userId.trim());

  @override
  void onInit() {
    super.onInit();
    _seedTokenBalance();
    loadAnalysts();
    loadActiveSubscriptions();
  }

  // --------------------------------------------------------------- selectors

  bool get hasSelection => selectedAnalyst.value != null;

  bool get isSubscribed => activeSubscriptions.isNotEmpty;

  /// Whether the user has room for one more analyst.
  bool get canSubscribeToMore =>
      activeSubscriptions.length < maxActiveSubscriptions;

  /// Ids to send as `analyst_subscription_ids` when saving the process.
  List<int> get activeSubscriptionIds => [
    for (final item in activeSubscriptions) item.id,
  ];

  int get platformFeeTokens =>
      selectedPackage.value?.aiTokensRequired ??
      justActivated.value?.aiTokensRequired ??
      0;

  bool get hasEnoughTokens => tokenBalance.value >= platformFeeTokens;

  int get tokenShortfall =>
      (platformFeeTokens - tokenBalance.value).clamp(0, platformFeeTokens);

  bool isSubscribedTo(Analyst analyst) =>
      _subscriptionForAnalyst(analyst.id) != null;

  Set<int> get subscribedAnalystIds => {
    for (final item in activeSubscriptions) item.analystId,
  };

  /// Sub-step shown in the header: 0 on the directory, 1-6 inside the
  /// subscription journey.
  int get subStep {
    switch (stage.value) {
      case AnalystSubscriptionStage.selection:
        return 0;
      case AnalystSubscriptionStage.profile:
        return 1;
      case AnalystSubscriptionStage.feeReview:
        return _hasToppedUp.value ? 5 : 2;
      case AnalystSubscriptionStage.tokenStore:
        return 3;
      case AnalystSubscriptionStage.tokensCredited:
        return 4;
      case AnalystSubscriptionStage.activated:
        return 6;
    }
  }

  // ------------------------------------------------------------- data loads

  Future<void> loadAnalysts() async {
    if (isLoadingAnalysts.value) return;
    isLoadingAnalysts.value = true;
    analystsError.value = '';
    try {
      final result = await _service.fetchAnalysts();
      if (!result.ok) {
        analystsError.value = result.message;
        return;
      }

      final list = result.data ?? const <Analyst>[];
      analysts.assignAll(list);

      if (list.isEmpty) {
        analystsError.value = 'No analysts are available right now.';
        return;
      }

      // Keep the current selection when it still exists, else open on the
      // first analyst so the directory is never shown empty-handed.
      final current = selectedAnalyst.value;
      selectedAnalyst.value = current == null
          ? list.first
          : (_analystById(current.id) ?? current);
    } finally {
      isLoadingAnalysts.value = false;
    }
  }

  /// Loads the subscriptions the user already holds, so the directory can
  /// mark them and the two-analyst limit is enforced before subscribing.
  Future<void> loadActiveSubscriptions() async {
    final id = _numericUserId;
    if (id == null) return;

    final result = await _service.fetchSubscriptions(id);
    if (!result.ok) return;

    // The history also carries `replaced` rows; only active ones count.
    final active = [
      for (final item in result.data ?? const <AnalystSubscription>[])
        if (item.isActive) item,
    ];
    activeSubscriptions.assignAll(
      active.take(maxActiveSubscriptions).toList(growable: false),
    );
  }

  Future<void> loadDetails(int analystId) async {
    if (isLoadingDetails.value) return;
    isLoadingDetails.value = true;
    detailsError.value = '';
    try {
      final result = await _service.fetchDetails(analystId);
      if (!result.ok) {
        detailsError.value = result.message;
        return;
      }

      final details = result.data;
      if (details == null) return;

      analystDetails.value = details;
      // The details response carries the profile copy the card lacks.
      selectedAnalyst.value = details.analyst;
      selectedPackage.value = _packageForSubscription(details);

      if (details.packages.isEmpty) {
        detailsError.value =
            'This analyst has no subscription package right now.';
      }
    } finally {
      isLoadingDetails.value = false;
    }
  }

  // -------------------------------------------------------------- navigation

  /// Selects an analyst from the directory. Returns the reason the tap was
  /// rejected, or null when the selection went through.
  String? selectAnalyst(Analyst analyst) {
    if (!canSubscribeToMore && !isSubscribedTo(analyst)) {
      return 'You can subscribe to a maximum of '
          '$maxActiveSubscriptions analysts.';
    }

    selectedAnalyst.value = analyst;
    analystDetails.value = null;
    selectedPackage.value = null;
    return null;
  }

  void selectPackage(AnalystPackage package) => selectedPackage.value = package;

  Future<void> openProfile() async {
    final analyst = selectedAnalyst.value;
    if (analyst == null) return;

    stage.value = AnalystSubscriptionStage.profile;
    if (analystDetails.value?.analyst.id != analyst.id) {
      await loadDetails(analyst.id);
    }
  }

  void openFeeReview() {
    if (selectedPackage.value == null) return;
    stage.value = AnalystSubscriptionStage.feeReview;
  }

  void openTokenStore() {
    selectedTokenPack.value ??= _smallestPackCovering(tokenShortfall);
    stage.value = AnalystSubscriptionStage.tokenStore;
  }

  void selectTokenPack(AiTokenPack pack) => selectedTokenPack.value = pack;

  void returnToFeeReview() => stage.value = AnalystSubscriptionStage.feeReview;

  /// Returns the step to the analyst directory, e.g. when the user walks
  /// back into this step from a later one.
  void showDirectory() => stage.value = AnalystSubscriptionStage.selection;

  /// Returns false when the step is already at its first screen, so the host
  /// flow can move back to the previous setup step.
  bool stepBack() {
    if (isProcessingPayment.value) return true;

    switch (stage.value) {
      case AnalystSubscriptionStage.selection:
        return false;
      case AnalystSubscriptionStage.profile:
        stage.value = AnalystSubscriptionStage.selection;
        return true;
      case AnalystSubscriptionStage.feeReview:
        stage.value = AnalystSubscriptionStage.profile;
        return true;
      case AnalystSubscriptionStage.tokenStore:
      case AnalystSubscriptionStage.tokensCredited:
        stage.value = AnalystSubscriptionStage.feeReview;
        return true;
      case AnalystSubscriptionStage.activated:
        // Already activated, so back returns to the directory instead of
        // unwinding the subscription.
        stage.value = AnalystSubscriptionStage.selection;
        return true;
    }
  }

  // ----------------------------------------------------------- subscription

  /// Activates the selected package. Returns an error message to show, or
  /// null on success.
  Future<String?> confirmSubscription() async {
    final analyst = selectedAnalyst.value;
    final package = selectedPackage.value;
    final id = _numericUserId;

    if (analyst == null || package == null) {
      return 'Please choose a subscription package.';
    }
    if (id == null) return 'Please sign in again to subscribe.';
    if (isProcessingPayment.value) return null;
    if (!hasEnoughTokens) return null;

    isProcessingPayment.value = true;
    try {
      final result = await _service.subscribe(
        userId: id,
        analystId: analyst.id,
        packageId: package.id,
      );
      if (!result.ok) return result.message;

      final receipt = result.data!;
      _rememberSubscription(receipt.subscription);
      if (receipt.analyst != null) selectedAnalyst.value = receipt.analyst;
      if (receipt.package != null) selectedPackage.value = receipt.package;

      // The platform fee is settled in the in-memory wallet; the backend
      // does not debit AI Tokens in this phase.
      _debitTokens(receipt.subscription.aiTokensRequired);

      stage.value = AnalystSubscriptionStage.activated;
      return null;
    } finally {
      isProcessingPayment.value = false;
    }
  }

  // ------------------------------------------------------------ token wallet

  /// Buys the selected AI Token pack and credits the wallet.
  Future<void> purchaseSelectedTokenPack() async {
    final pack = selectedTokenPack.value;
    if (pack == null || isProcessingPayment.value) return;

    await _payDummy();

    _creditTokens(pack.totalTokens);
    lastCreditedTokens.value = pack.totalTokens;
    _hasToppedUp.value = true;
    stage.value = AnalystSubscriptionStage.tokensCredited;
  }

  /// Stands in for the token checkout until the wallet endpoints exist.
  Future<void> _payDummy() async {
    isProcessingPayment.value = true;
    try {
      await Future<void>.delayed(_simulatedPaymentDuration);
    } finally {
      isProcessingPayment.value = false;
    }
  }

  void _creditTokens(int tokens) {
    if (tokens <= 0) return;
    tokenBalance.value += tokens;
  }

  void _debitTokens(int tokens) {
    if (tokens <= 0) return;
    tokenBalance.value = (tokenBalance.value - tokens).clamp(0, 1 << 31);
  }

  AiTokenPack _smallestPackCovering(int tokens) {
    for (final pack in tokenPacks) {
      if (pack.totalTokens >= tokens) return pack;
    }
    return tokenPacks.last;
  }

  /// Opening wallet balance. Nothing is cached on the device: the balance
  /// mirrors the live coin wallet when it is loaded, and otherwise starts
  /// from the stand-in balance until the wallet endpoints exist.
  void _seedTokenBalance() {
    final wallet = Get.isRegistered<CreditsController>()
        ? Get.find<CreditsController>().balance.value
        : 0;

    tokenBalance.value = wallet > 0 ? wallet : _openingTokenBalance;
  }

  // ------------------------------------------------------------------ helpers

  Analyst? _analystById(int id) {
    for (final analyst in analysts) {
      if (analyst.id == id) return analyst;
    }
    return null;
  }

  AnalystSubscription? _subscriptionForAnalyst(int analystId) {
    for (final item in activeSubscriptions) {
      if (item.analystId == analystId) return item;
    }
    return null;
  }

  /// Adds the new subscription, replacing the one it supersedes when the
  /// user picked a different package for an analyst they already follow.
  void _rememberSubscription(AnalystSubscription subscription) {
    activeSubscriptions
      ..removeWhere((item) => item.analystId == subscription.analystId)
      ..add(subscription);
    justActivated.value = subscription;
  }

  /// Prefers the package the user is already subscribed to.
  AnalystPackage? _packageForSubscription(AnalystDetails details) {
    final active = _subscriptionForAnalyst(details.analyst.id);
    if (active != null) {
      for (final package in details.packages) {
        if (package.id == active.analystPackageId) return package;
      }
    }
    return details.defaultPackage;
  }
}
