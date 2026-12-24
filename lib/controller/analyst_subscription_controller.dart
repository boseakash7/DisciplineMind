import 'dart:async';

import 'package:get/get.dart';

import '../model/analyst_models.dart';
import '../model/process_instrument_model.dart';
import '../services/analyst_checkout.dart';
import '../services/analyst_service.dart';
import '../services/mitc_signer.dart';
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
    this.requiresSelection = false,
    AnalystSelection? selection,
    AnalystCheckout? checkout,
    MitcSigner? signer,
  }) : _service = service ?? AnalystService(),
       _checkout = checkout ?? AnalystCheckout(),
       _signer = signer ?? MitcSigner(),
       _selection = selection;

  /// Application user id, as carried by the setup flow.
  final String userId;

  /// Order of the MITC and the payment, set per analyst by the backend. Fixed
  /// when the journey begins, so a change made meanwhile cannot skip the MITC.
  bool _mitcBeforePayment = true;
  bool get showMitcBeforePayment => _mitcBeforePayment;

  /// Whether the chosen analyst's MITC is signed on Digio. The profile is the
  /// fresher answer, when it was loaded.
  bool get mitcSignRequired {
    final analyst = selectedAnalyst.value;
    final details = analystDetails.value?.analyst;
    return (details != null && details.id == analyst?.id ? details : analyst)
            ?.mitcSignRequired ??
        false;
  }

  final AnalystService _service;
  final AnalystCheckout _checkout;
  final MitcSigner _signer;

  /// Set by the setup flow, which asks for the segment and instrument first:
  /// no analyst is loaded until [setSelection] says what they must cover.
  final bool requiresSelection;

  /// Limits the directory to analysts available for this selection. Null
  /// lists everyone.
  AnalystSelection? _selection;

  /// Drops the answer to a request whose selection has since changed.
  int _analystsRequest = 0;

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

  final searchResults = <Analyst>[].obs;
  final isSearching = false.obs;
  final searchError = ''.obs;

  static const Duration _searchDelay = Duration(milliseconds: 350);
  Timer? _searchTimer;

  /// Drops the answer to a search whose text has since changed.
  int _searchRequest = 0;

  /// The analysts shown under Featured Research Analysts.
  List<Analyst> get featuredAnalysts => [
    for (final analyst in analysts)
      if (analyst.isFeatured) analyst,
  ];

  /// Why the featured list is empty.
  String get featuredError => analystsError.value.isEmpty
      ? 'No featured analysts for your selection yet. '
            'Go back and use Search to find one.'
      : analystsError.value;

  /// Searches on the backend once the user pauses typing.
  void search(String text) {
    _searchTimer?.cancel();
    _searchRequest++;
    searchQuery.value = text;
    searchResults.clear();
    searchError.value = '';
    isSearching.value = text.trim().isNotEmpty;
    if (isSearching.value) _searchTimer = Timer(_searchDelay, runSearch);
  }

  Future<void> runSearch() async {
    final query = searchQuery.value.trim();
    if (query.isEmpty) return;
    final request = ++_searchRequest;
    isSearching.value = true;
    searchError.value = '';
    final result = await _service.fetchAnalysts(
      selection: _selection,
      query: query,
    );
    if (request != _searchRequest) return;
    isSearching.value = false;
    if (result.ok) {
      searchResults.assignAll(result.data ?? const <Analyst>[]);
    } else {
      searchError.value = result.message;
    }
  }

  @override
  void onClose() {
    _searchTimer?.cancel();
    super.onClose();
  }

  void openDiscovery() {
    searchSelected.value = false;
    search('');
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

  /// Active subscriptions to analysts available for the current selection.
  /// One the user holds for some other instrument does not count here.
  List<AnalystSubscription> get journeySubscriptions => _selection == null
      ? activeSubscriptions
      : [
          for (final item in activeSubscriptions)
            if (_analystById(item.analystId) != null) item,
        ];

  bool get isSubscribed => activeSubscriptionIds.isNotEmpty;

  /// Whether [analyst] was paid for but its MITC is still to be accepted.
  bool isMitcPending(Analyst analyst) =>
      _subscriptionForAnalyst(analyst.id)?.mitcPending ?? false;

  /// Whether this journey has room for one more analyst.
  bool get canSubscribeToMore =>
      journeySubscriptions.length < subscriptionLimit &&
      activeSubscriptions.length < maxActiveSubscriptions;

  /// True when the account could hold another analyst even though this
  /// journey will not add it — the setup flow, which stops at one.
  bool get canSubscribeToMoreLater =>
      activeSubscriptions.length < maxActiveSubscriptions;

  /// Ids to send as `analyst_subscription_ids` when saving the process. One
  /// whose MITC is not accepted yet is left out.
  List<int> get activeSubscriptionIds => [
    for (final item in journeySubscriptions)
      if (!item.mitcPending) item.id,
  ];

  int get platformFeeTokens =>
      selectedPackage.value?.aiTokensRequired ??
      justActivated.value?.aiTokensRequired ??
      0;

  /// Whether the fee is paid through Razorpay before activation.
  bool get paymentRequired => analystDetails.value?.paymentRequired ?? false;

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

  /// Limits the directory to analysts available for [selection]. A changed
  /// selection clears the previous analysts before the new ones load, so one
  /// that does not cover it is never shown.
  Future<void> setSelection(AnalystSelection selection) async {
    if (_selection == selection &&
        (isLoadingAnalysts.value || analysts.isNotEmpty)) {
      return;
    }
    _selection = selection;
    analysts.clear();
    selectedAnalyst.value = null;
    analystDetails.value = null;
    selectedPackage.value = null;
    openDiscovery();
    await loadAnalysts();
  }

  Future<void> loadAnalysts() async {
    if (requiresSelection && _selection == null) return;
    final request = ++_analystsRequest;
    isLoadingAnalysts.value = true;
    analystsError.value = '';
    try {
      final result = await _service.fetchAnalysts(selection: _selection);
      if (request != _analystsRequest) return;
      if (!result.ok) {
        analystsError.value = result.message;
        return;
      }

      final list = result.data ?? const <Analyst>[];
      analysts.assignAll(list);

      if (list.isEmpty) {
        analystsError.value = _selection == null
            ? 'No analysts are available right now.'
            : 'No analysts are available for your selection yet. '
                  'Go back to choose a different one.';
        return;
      }

      // Keep the current selection when it still exists, else open on the
      // first analyst so the directory is never shown empty-handed.
      final current = selectedAnalyst.value;
      selectedAnalyst.value = current == null
          ? list.first
          : (_analystById(current.id) ?? current);
    } finally {
      if (request == _analystsRequest) isLoadingAnalysts.value = false;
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
      return subscriptionLimit == 1 && journeySubscriptions.isNotEmpty
          ? 'You can follow one analyst while setting up. Add another later '
                'from My Analyst Subscriptions.'
          : 'You can subscribe to a maximum of '
                '$maxActiveSubscriptions analysts.';
    }

    // A search result counts as available even if the full list never loaded.
    if (_analystById(analyst.id) == null) analysts.add(analyst);
    selectedAnalyst.value = analyst;
    analystDetails.value = null;
    selectedPackage.value = null;
    return null;
  }

  /// Opens the profile of an analyst whose month has ended, to buy it again.
  /// Returns why it cannot be bought, or null.
  Future<String?> startRenewal(int analystId) async {
    await Future.wait([loadAnalysts(), loadActiveSubscriptions()]);
    final analyst = _analystById(analystId);
    if (analyst == null) {
      return analystsError.value.isNotEmpty
          ? analystsError.value
          : 'This analyst is not available for your current trading process.';
    }
    final rejected = selectAnalyst(analyst);
    if (rejected == null) await openProfile();
    return rejected;
  }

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
    _mitcBeforePayment = selectedAnalyst.value?.mitcBeforePayment ?? true;
    if (showMitcBeforePayment) {
      stage.value = AnalystSubscriptionStage.terms;
      return;
    }
    await _openFeeReview();
  }

  /// Returns to the MITC of an analyst the user paid for but left before
  /// accepting.
  void resumeMitc(Analyst analyst) {
    justActivated.value = _subscriptionForAnalyst(analyst.id);
    _mitcBeforePayment = false;
    stage.value = AnalystSubscriptionStage.terms;
  }

  /// Returns an error message to show, or null once the MITC is accepted.
  Future<String?> acceptTerms() async {
    if (stage.value != AnalystSubscriptionStage.terms) return null;
    if (isProcessingPayment.value) return null;

    isProcessingPayment.value = true;
    try {
      final error = await _signMitc() ?? await _acceptPaidMitc();
      if (error != null) return error;
    } finally {
      isProcessingPayment.value = false;
    }

    if (showMitcBeforePayment) {
      await _openFeeReview();
    } else {
      stage.value = AnalystSubscriptionStage.activated;
    }
    return null;
  }

  /// Has the MITC signed on Digio when this analyst needs that. A signature
  /// that is already there, for example from last month, is used again.
  Future<String?> _signMitc() async {
    final analyst = selectedAnalyst.value;
    if (analyst == null || !mitcSignRequired) return null;
    final id = _numericUserId;
    if (id == null) return 'Please sign in again to sign the MITC.';

    final started = await _service.signMitc(userId: id, analystId: analyst.id);
    if (!started.ok) return started.message;
    if (started.data!.signed) return null;
    if (started.data!.signUrl == null)
      return 'Could not open the signing page.';

    await _signer.open(started.data!);
    final checked = await _service.signMitc(
      userId: id,
      analystId: analyst.id,
      check: true,
    );
    if (!checked.ok) return checked.message;
    return checked.data!.signed
        ? null
        : 'The MITC is not signed yet. If you just signed it, try again in a '
              'moment.';
  }

  /// Payment first: finishes the subscription that was waiting for the MITC.
  Future<String?> _acceptPaidMitc() async {
    if (showMitcBeforePayment) return null;
    final subscription = justActivated.value;
    final id = _numericUserId;
    if (subscription == null || id == null) {
      return 'Please sign in again to accept the MITC.';
    }
    final result = await _service.acceptMitc(
      userId: id,
      subscriptionId: subscription.id,
    );
    if (!result.ok) return result.message;
    _rememberSubscription(subscription.copyWith(mitcPending: false));
    return null;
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
        search('');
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
      final AnalystSubscriptionReceipt receipt;
      if (paymentRequired) {
        final (paid, error) = await _pay(id, analyst, package);
        if (paid == null) return error;
        receipt = paid;
      } else {
        final result = await _service.subscribe(
          userId: id,
          analystId: analyst.id,
          packageId: package.id,
          mitcAccepted: showMitcBeforePayment,
        );
        if (!result.ok) return result.message;
        receipt = result.data!;
      }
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

  /// One payment for one month. The order is looked up again on every try, so
  /// a payment whose confirmation was lost is found instead of charged twice.
  Future<(AnalystSubscriptionReceipt?, String?)> _pay(
    int userId,
    Analyst analyst,
    AnalystPackage package,
  ) async {
    final created = await _service.createOrder(
      userId: userId,
      analystId: analyst.id,
      packageId: package.id,
      mitcAccepted: showMitcBeforePayment,
    );
    if (!created.ok) return (null, created.message);
    final order = created.data!.order;
    if (order == null) return (created.data!.receipt, _unconfirmed);

    final checkout = await _checkout.pay(order);
    if (checkout.error != null) return (null, checkout.error);

    final verified = await _service.verifyOrder(
      userId: userId,
      razorpayOrderId: order.razorpayOrderId,
      razorpayPaymentId: checkout.paymentId,
      razorpaySignature: checkout.signature,
    );
    return (
      verified.data?.receipt,
      verified.data?.refundMessage ?? _unconfirmed,
    );
  }

  static const String _unconfirmed =
      'We could not confirm your payment yet. Tap Pay again in a moment: if it '
      'went through, you will not be charged twice.';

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
