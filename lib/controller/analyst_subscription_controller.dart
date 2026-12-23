import 'package:get/get.dart';

import '../model/analyst_models.dart';
import '../services/analyst_service.dart';
import 'analyst_follow_actions.dart';
import 'credits_controller.dart';

/// Screens of the analyst step, in the order the user walks through them.
enum AnalystSubscriptionStage {
  discovery,
  search,

  /// Pick an analyst from the directory.
  selection,

  /// Full analyst profile, opened from "View Analyst Profile".
  profile,

  /// Advisory fee + platform fee breakdown before activating.
  feeReview,

  terms,

  /// Subscription activated.
  activated,
}

/// Drives the "Choose Your Analyst" step of the trading process setup:
/// the analyst directory, the profile, the subscription review and
/// activation.
///
/// Analysts, packages and subscriptions come from the analyst endpoints and
/// nothing is cached on the device. The Zeno AI platform fee is settled in
/// AI Tokens, which are the coins of the live wallet — top-ups run through
/// the Buy AI Credits checkout, so nothing is simulated here.
class AnalystSubscriptionController extends GetxController
    with AnalystFollowActions {
  AnalystSubscriptionController({
    required this.userId,
    AnalystService? service,
    this.subscriptionLimit = maxActiveSubscriptions,
    this.showMitcBeforePayment = true,
  }) : _service = service ?? AnalystService();

  /// Application user id, as carried by the setup flow.
  final String userId;

  /// Local default until the backend supplies the order for this journey.
  final bool showMitcBeforePayment;

  final AnalystService _service;

  /// How many analysts this journey may end with. The setup flow passes 1 —
  /// a second analyst is added later from My Analyst Subscriptions — while
  /// the standalone journey allows the full [maxActiveSubscriptions].
  final int subscriptionLimit;

  /// The backend keeps at most two active analyst subscriptions per user.
  static const int maxActiveSubscriptions = 2;

  /// Stand-in balance used only until the live coin wallet is loaded.
  static const int _openingTokenBalance = 180;

  static const int subStepCount = 4;

  // ---------------------------------------
  //---------------------- directory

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

  /// AI Token balance, mirrored from the live coin wallet.
  final tokenBalance = 0.obs;

  // ------------------------------------------------------------------ stage

  final stage = AnalystSubscriptionStage.discovery.obs;
  final searchSelected = false.obs;
  final searchQuery = ''.obs;

  List<Analyst> get searchResults {
    final query = searchQuery.value.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return analysts
        .where(
          (analyst) =>
              analyst.name.toLowerCase().contains(query) ||
              analyst.sebiRegistrationNo.toLowerCase().contains(query),
        )
        .toList();
  }

  void openDiscovery() {
    searchSelected.value = false;
    searchQuery.value = '';
    stage.value = AnalystSubscriptionStage.discovery;
  }

  void openDirectoryOrSearch() {
    stage.value = searchSelected.value
        ? AnalystSubscriptionStage.search
        : AnalystSubscriptionStage.selection;
  }

  int? get _numericUserId => int.tryParse(userId.trim());

  @override
  AnalystService get followService => _service;

  @override
  int? get followUserId => _numericUserId;

  @override
  void onInit() {
    super.onInit();
    _seedTokenBalance();
    loadAnalysts();
    loadActiveSubscriptions();
  }

  /// Mirrors the confirmed follow state onto the active list and onto the
  /// receipt the success screen is showing.
  @override
  void onFollowStateChanged(int analystId, bool isFollowing) {
    for (var i = 0; i < activeSubscriptions.length; i++) {
      final item = activeSubscriptions[i];
      if (item.analystId == analystId && item.isFollowing != isFollowing) {
        activeSubscriptions[i] = item.copyWith(isFollowing: isFollowing);
      }
    }

    final activated = justActivated.value;
    if (activated != null && activated.analystId == analystId) {
      justActivated.value = activated.copyWith(isFollowing: isFollowing);
    }
  }

  // --------------------------------------------------------------- selectors

  bool get hasSelection => selectedAnalyst.value != null;

  bool get isSubscribed => activeSubscriptions.isNotEmpty;

  /// Whether this journey has room for one more analyst.
  bool get canSubscribeToMore => activeSubscriptions.length < subscriptionLimit;

  /// True when the account could hold another analyst even though this
  /// journey will not add it — the setup flow, which stops at one.
  bool get canSubscribeToMoreLater =>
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

  /// Whether this analyst's signals are being delivered. Only meaningful for
  /// an analyst the user is subscribed to; true for the rest, so a
  /// not-yet-subscribed analyst is never shown as paused.
  bool isFollowing(Analyst analyst) =>
      _subscriptionForAnalyst(analyst.id)?.isFollowing ?? true;

  Set<int> get subscribedAnalystIds => {
    for (final item in activeSubscriptions) item.analystId,
  };

  /// Subscribed analysts whose delivery the user has unfollowed.
  Set<int> get pausedAnalystIds => {
    for (final item in activeSubscriptions)
      if (!item.isFollowing) item.analystId,
  };

  /// Sub-step shown in the header: 0 on the directory, 1-4 inside the
  /// subscription journey.
  int get subStep {
    switch (stage.value) {
      case AnalystSubscriptionStage.discovery:
      case AnalystSubscriptionStage.search:
      case AnalystSubscriptionStage.selection:
        return 0;
      case AnalystSubscriptionStage.profile:
        return 1;
      case AnalystSubscriptionStage.feeReview:
        return showMitcBeforePayment ? 3 : 2;
      case AnalystSubscriptionStage.terms:
        return showMitcBeforePayment ? 2 : 3;
      case AnalystSubscriptionStage.activated:
        return 4;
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
      return subscriptionLimit == 1
          ? 'You can follow one analyst while setting up. Add another later '
                'from My Analyst Subscriptions.'
          : 'You can subscribe to a maximum of '
                '$subscriptionLimit analysts.';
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
    await _ensureDetails(analyst);
  }

  Future<void> beginSubscription() async {
    if (stage.value != AnalystSubscriptionStage.profile ||
        selectedPackage.value == null) {
      return;
    }
    if (showMitcBeforePayment) {
      stage.value = AnalystSubscriptionStage.terms;
      return;
    }
    await _openFeeReview();
  }

  Future<void> acceptTerms() async {
    if (stage.value != AnalystSubscriptionStage.terms) return;
    if (showMitcBeforePayment) {
      await _openFeeReview();
    } else {
      stage.value = AnalystSubscriptionStage.activated;
    }
  }

  Future<void> _openFeeReview() async {
    stage.value = AnalystSubscriptionStage.feeReview;
    await refreshTokenBalance();
  }

  /// Loads the packages and profile copy for [analyst] unless they are the
  /// ones already in hand.
  Future<void> _ensureDetails(Analyst analyst) async {
    if (analystDetails.value?.analyst.id == analyst.id) return;
    await loadDetails(analyst.id);
  }

  /// Returns false when the step is already at its first screen, so the host
  /// flow can move back to the previous setup step.
  bool stepBack() {
    if (isProcessingPayment.value) return true;

    switch (stage.value) {
      case AnalystSubscriptionStage.discovery:
        return false;
      case AnalystSubscriptionStage.search:
        searchQuery.value = '';
        stage.value = AnalystSubscriptionStage.discovery;
        return true;
      case AnalystSubscriptionStage.selection:
        stage.value = AnalystSubscriptionStage.discovery;
        return true;
      case AnalystSubscriptionStage.profile:
        stage.value = searchSelected.value
            ? AnalystSubscriptionStage.search
            : AnalystSubscriptionStage.selection;
        return true;
      case AnalystSubscriptionStage.terms:
        // A completed payment must never be reopened from MITC.
        if (showMitcBeforePayment) {
          stage.value = AnalystSubscriptionStage.profile;
        }
        return true;
      case AnalystSubscriptionStage.feeReview:
        stage.value = showMitcBeforePayment
            ? AnalystSubscriptionStage.terms
            : AnalystSubscriptionStage.profile;
        return true;
      case AnalystSubscriptionStage.activated:
        // Already activated, so back returns to the directory instead of
        // unwinding the subscription.
        searchSelected.value = false;
        stage.value = AnalystSubscriptionStage.selection;
        return true;
    }
  }

  // ----------------------------------------------------------- subscription

  /// Activates the selected package. Returns an error message to show, or
  /// null on success.
  Future<String?> confirmSubscription() async {
    if (stage.value != AnalystSubscriptionStage.feeReview) return null;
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

      // The server's count is authoritative. If it disagrees with the local
      // list the list is stale — usually because the initial load failed —
      // and "Add Another Analyst" would otherwise offer a slot the backend
      // will reject with "Maximum 2 active analyst subscriptions allowed".
      final serverCount = receipt.activeSubscriptionCount;
      if (serverCount != null && serverCount != activeSubscriptions.length) {
        await loadActiveSubscriptions();
      }

      // The platform fee is settled in the in-memory wallet; the backend
      // does not debit AI Tokens in this phase.
      _debitTokens(receipt.subscription.aiTokensRequired);

      stage.value = showMitcBeforePayment
          ? AnalystSubscriptionStage.activated
          : AnalystSubscriptionStage.terms;
      return null;
    } finally {
      isProcessingPayment.value = false;
    }
  }

  // ------------------------------------------------------------ token wallet

  /// Pulls the live coin wallet in, so a top-up bought on the Buy AI Credits
  /// screen is reflected here. A no-op when the wallet is not loaded in this
  /// session, which leaves the balance the step opened with.
  Future<void> refreshTokenBalance() async {
    if (!Get.isRegistered<CreditsController>()) return;

    final credits = Get.find<CreditsController>();
    await credits.refreshWallet();

    // A failed refresh still leaves the last known balance, which already
    // carries anything bought in this session.
    if (credits.walletError.value.isEmpty || credits.balance.value > 0) {
      tokenBalance.value = credits.balance.value;
    }
  }

  void _debitTokens(int tokens) {
    if (tokens <= 0) return;
    tokenBalance.value = (tokenBalance.value - tokens).clamp(0, 1 << 31);
  }

  /// Opening wallet balance. Nothing is cached on the device: the balance
  /// mirrors the live coin wallet when it is loaded, and otherwise starts
  /// from the stand-in balance until the wallet is fetched.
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
