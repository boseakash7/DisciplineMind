import 'dart:async';
import 'package:discipline_mind/ui/widgets/app_motion.dart';
import 'dart:io';
import 'dart:math' as math;

import 'package:discipline_mind/controller/analyst_subscription_controller.dart';
import 'package:discipline_mind/model/process_instrument_model.dart';
import 'package:discipline_mind/services/process_instrument_service.dart';
import 'package:discipline_mind/services/api/api_services.dart';
import 'package:discipline_mind/services/api/api_url.dart';
import 'package:discipline_mind/services/app_block_preferences_service.dart';
import 'package:discipline_mind/services/app_diagnostic_logger.dart';
import 'package:discipline_mind/services/native_app_block_service.dart';
import 'package:discipline_mind/services/trading_apps_service.dart';
import 'package:discipline_mind/services/trading_block_bootstrap.dart';
import 'package:discipline_mind/services/app_url_launcher.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/analyst_subscription_step.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/widgets/analyst_state_views.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/widgets/setup_choice_card.dart';
import 'package:discipline_mind/ui/main_home/widgets/process_completed_screen.dart';
import 'package:discipline_mind/ui/main_home/widgets/setup_step_header.dart';
import 'package:discipline_mind/ui/widgets/app_toast.dart';
import 'package:discipline_mind/ui/widgets/broker_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

// ============================================================================
// TYPE SCALE â€” single source of truth for text sizes across this flow.
// ============================================================================
class _Type {
  static const double micro = 10;
  static const double caption = 11;
  static const double body = 12;
  static const double bodyStrong = 12;
  static const double label = 13;
  static const double value = 14;
  static const double cardTitle = 15;
  static const double sectionTitle = 16;
  static const double screenSubtitle = 13;
  static const double screenTitle = 20;
  static const double heading = 24;
  static const double buttonLabel = 15;
  static const double logo = 47;
  static const double logoBadge = 22;
  static const double hero = 56;
}

enum _TradingSetup { zenoSignals, custom }

class TradingProcessScreen extends StatefulWidget {
  const TradingProcessScreen({
    super.key,
    required this.userId,
    this.skipWelcome = false,
    this.instrumentService = const ProcessInstrumentService(),
  });

  final String userId;
  final bool skipWelcome;

  /// Overridden in tests; the live endpoint is used otherwise.
  final ProcessInstrumentService instrumentService;

  @override
  State<TradingProcessScreen> createState() => _TradingProcessScreenState();
}

class _TradingProcessScreenState extends State<TradingProcessScreen>
    with WidgetsBindingObserver {
  late final PageController _pageController = PageController(
    initialPage: widget.skipWelcome ? _segmentPage : _welcomePage,
  );

  /// False when another screen already owns the analyst controller, so this
  /// screen reuses it instead of replacing (and later deleting) it.
  late final bool _ownsAnalystSubscription =
      !Get.isRegistered<AnalystSubscriptionController>(tag: widget.userId);

  late final AnalystSubscriptionController _analystSubscription =
      _ownsAnalystSubscription
      ? Get.put(
          AnalystSubscriptionController(
            userId: widget.userId,
            // Setting up the process commits to one analyst; the second is
            // added later from My Analyst Subscriptions.
            subscriptionLimit: 1,
            requiresSelection: true,
          ),
          tag: widget.userId,
        )
      : Get.find<AnalystSubscriptionController>(tag: widget.userId);
  final TextEditingController _capitalController = TextEditingController();
  final FocusNode _capitalFocusNode = FocusNode();

  // ============================================================
  // COLORS
  // ============================================================

  static const Color purple = Color(0xFF4A22F4);
  static const Color violet = Color(0xFF983BF4);
  static const Color ink = Color(0xFF10122D);
  static const Color grey = Color(0xFF70717F);

  static const Color border = Color(0xFFE2E0E9);

  static const Color green = Color(0xFF208052);
  static const Color lightGreen = Color(0xFFF0FAF6);

  static const Color red = Color(0xFFCC3B4D);

  static const Color disabled = Color(0xFFB8B4C5);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [purple, violet],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  // ============================================================
  // CAPITAL LIMITS
  // ============================================================

  static const int minCapital = 1000;
  static const int maxCapital = 999999999;

  // ============================================================
  // PAGES
  //
  // Every page after the welcome screen is a numbered step, so the page
  // index doubles as the "Step x of 8" number.
  // ============================================================

  static const int _welcomePage = 0;
  static const int _segmentPage = 1;
  static const int _instrumentPage = 2;
  static const int _setupPage = 3;
  static const int _analystPage = 4;
  static const int _capitalPage = 5;
  static const int _brokerPage = 6;
  static const int _overlayPermissionPage = 7;
  static const int _usagePermissionPage = 8;
  static const int _successPage = 9;

  /// Confirmation shown after `process/setup` has run. It sits outside the
  /// numbered steps: no header, no back, and the only way out is "Got It".
  static const int _completedPage = 10;

  // ============================================================
  // HIDDEN STEPS
  //
  // Step 5 (trading capital) is hidden for now. The process API still
  // requires a capital, so [_hiddenTradingCapital] is sent instead of an
  // amount the user typed. Set [_hideCapitalStep] back to false to bring
  // the step â€” and its input â€” back exactly as it was.
  //
  // On the Zeno AI signals path the step holds nothing but the capital, so
  // the page is skipped entirely and the remaining steps renumber (7 in
  // total). On the own-setup path the same page also carries trades per day
  // and market entry time, so it stays as a rules-only step.
  // ============================================================

  static const bool _hideCapitalStep = true;
  static const int _hiddenTradingCapital = 2000;

  /// True while the capital page carries nothing left to show.
  bool get _skipCapitalPage => _hideCapitalStep && _followsZenoSignals;

  /// Steps the user actually sees, hidden ones excluded.
  int get _visibleStepCount => _skipCapitalPage
      ? SetupFlowStep.totalSteps - 1
      : SetupFlowStep.totalSteps;

  /// Page index to the step number shown in the header.
  int _displayStep(int page) =>
      _skipCapitalPage && page > _capitalPage ? page - 1 : page;

  // ============================================================
  // STATE
  // ============================================================

  late int currentPage = widget.skipWelcome ? _segmentPage : _welcomePage;

  String? tradingSegment;
  String? instrument;

  /// `option_buying` or `option_selling`; asked only in the options segment.
  String? optionTradeType;

  /// What step 2 offers for [tradingSegment]; null until it has loaded.
  InstrumentChoices? _instrumentChoices;
  String? _instrumentsError;
  String? brokerage;

  _TradingSetup _tradingSetup = _TradingSetup.zenoSignals;

  bool get _followsZenoSignals => _tradingSetup == _TradingSetup.zenoSignals;

  // The existing process API requires a trade limit and market entry time.
  int? get _effectiveTradesPerDay => _followsZenoSignals ? 1 : tradesPerDay;

  int tradingCapital = _hideCapitalStep ? _hiddenTradingCapital : 0;
  int? tradesPerDay;
  TimeOfDay? marketEntryTimeOfDay = const TimeOfDay(hour: 9, minute: 15);

  bool termsAccepted = false;
  bool _isCapitalEditable = false;
  bool _isSubmitting = false;

  int get maxRiskPerTrade => (tradingCapital * 0.02).round();

  String get capitalInWords => tradingCapital > 0
      ? '${_numberToWordsIndian(tradingCapital)} Rupees Only'
      : 'Zero Rupees Only';

  bool get isCapitalValid =>
      tradingCapital >= minCapital && tradingCapital <= maxCapital;

  bool get _capitalStepValid =>
      isCapitalValid &&
      (_followsZenoSignals ||
          (tradesPerDay != null && marketEntryTimeOfDay != null));

  String? get capitalErrorText {
    if (tradingCapital <= 0) return 'Enter your trading capital';
    if (tradingCapital < minCapital) {
      return 'Minimum capital is â‚¹${_formatIndianNumber(minCapital)}';
    }
    if (tradingCapital > maxCapital) {
      return 'Maximum capital is â‚¹${_formatIndianNumber(maxCapital)}';
    }
    return null;
  }

  // ============================================================
  // PERMISSIONS (merged in from the old post-login permission screen)
  // ============================================================

  final _blockService = NativeAppBlockService();
  final _prefs = AppBlockPreferencesService();

  bool _permissionBusy = false;
  bool _hasOverlay = false;
  bool _hasUsage = false;

  // Guards against overlapping calls to _refreshPermissions (e.g. the
  // lifecycle "resumed" callback firing while another check is in flight).
  bool _refreshInFlight = false;

  // True while we are waiting for the user to come back from the system
  // Settings screen after tapping "Enable Permission". Used so we only
  // show the "please grant" toast once they've actually had a chance to
  // grant it (on resume), never before.
  bool _awaitingPermissionResult = false;

  bool get _allPermissionsGranted => _hasOverlay && _hasUsage;

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    _refreshPermissions();

    _capitalFocusNode.addListener(() {
      if (!_capitalFocusNode.hasFocus && mounted) {
        setState(() {
          _isCapitalEditable = false;
        });
      }
    });
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    _capitalController.dispose();
    _capitalFocusNode.dispose();
    if (_ownsAnalystSubscription) {
      Get.delete<AnalystSubscriptionController>(tag: widget.userId);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      final wasAwaitingResult = _awaitingPermissionResult;
      _awaitingPermissionResult = false;

      _refreshPermissions(showToastIfMissing: wasAwaitingResult).then((_) {
        if (!mounted) return;
        if (_permissionBusy) {
          setState(() => _permissionBusy = false);
        }
      });
    }
  }

  /// Single source of truth for checking + reacting to permission state.
  /// Only this method decides whether to auto-advance to the next step,
  /// which avoids the double-trigger race that used to happen when both
  /// the button-tap flow and the app-resume flow tried to advance pages
  /// independently.
  Future<void> _refreshPermissions({bool showToastIfMissing = false}) async {
    if (!Platform.isAndroid) return;
    if (!mounted) return;
    if (_refreshInFlight) return;
    _refreshInFlight = true;

    try {
      final p = await _blockService.checkPermissions();
      if (!mounted) return;

      final newOverlay = p['hasOverlayPermission'] == true;
      final newUsage = p['hasUsageStatsPermission'] == true;

      setState(() {
        _hasOverlay = newOverlay;
        _hasUsage = newUsage;
      });

      if (newOverlay && newUsage) {
        checkAndStartTradingBlockIfPermitted(explicitUserId: widget.userId);
      }

      if (!mounted) return;

      // Only advance / warn based on whichever permission step the user
      // is actually sitting on right now.
      if (currentPage == _overlayPermissionPage) {
        if (newOverlay) {
          nextPage();
        } else if (showToastIfMissing) {
          AppToast.showToast(
            'Please grant the "Display over other apps" permission.',
          );
        }
      } else if (currentPage == _usagePermissionPage) {
        if (newUsage) {
          nextPage();
        } else if (showToastIfMissing) {
          AppToast.showToast('Please grant the "Usage Access" permission.');
        }
      }
    } finally {
      _refreshInFlight = false;
    }
  }

  Future<void> _requestOverlayPermission() async {
    setState(() {
      _permissionBusy = true;
      _awaitingPermissionResult = true;
    });
    // This opens the system Settings screen. We do NOT check the result
    // here â€” the app will be paused while the user is in Settings, and
    // didChangeAppLifecycleState(resumed) will pick up the result as soon
    // as they come back. Checking here on a fixed timer used to race with
    // that callback and could fire navigation twice.
    await _blockService.requestOverlayPermission();
  }

  Future<void> _requestUsagePermission() async {
    setState(() {
      _permissionBusy = true;
      _awaitingPermissionResult = true;
    });
    await _blockService.requestUsageStatsPermission();
  }

  // ============================================================
  // NAVIGATION
  //
  // Pages: Welcome, Segment, Instrument, Setup, Analyst, Capital, Broker,
  // Permissions (two pages) and Success. See the page constants above.
  // ============================================================

  void nextPage() {
    if (!mounted) return;
    // Also covers the completion page, which only [_showProcessCompleted]
    // may move to and which nothing may move on from.
    if (currentPage >= _successPage) return;

    if (currentPage == _capitalPage && !_capitalStepValid) {
      setState(() {});
      return;
    }

    if (currentPage == _analystPage && !_analystSubscription.isSubscribed) {
      AppToast.showToast('Please subscribe to an analyst to continue');
      return;
    }

    var next = currentPage + 1;

    if (next == _capitalPage && _skipCapitalPage) next = _brokerPage;

    if (Platform.isAndroid) {
      if (next == _overlayPermissionPage && _hasOverlay) {
        next = _usagePermissionPage;
      }
      if (next == _usagePermissionPage && _hasUsage) next = _successPage;
    } else if (next == _overlayPermissionPage) {
      // No permission steps needed off Android.
      next = _successPage;
    }

    setState(() {
      currentPage = next;
    });

    if (mounted && _pageController.hasClients) {
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  void previousPage() {
    if (!mounted) return;

    // The process is already saved by the time the completion page shows,
    // so there is nothing behind it to step back into.
    if (currentPage == _completedPage) return;

    // The analyst step runs its own sub-flow; let it unwind first.
    if (currentPage == _analystPage && _analystSubscription.stepBack()) {
      return;
    }

    final floor = widget.skipWelcome ? _segmentPage : _welcomePage;
    if (currentPage <= floor) return;

    var previous = currentPage - 1;

    if (!Platform.isAndroid &&
        (previous == _overlayPermissionPage ||
            previous == _usagePermissionPage)) {
      previous = _brokerPage;
    }

    if (previous == _capitalPage && _skipCapitalPage) previous = _analystPage;

    // Re-entering the analyst step always starts with analyst discovery.
    if (previous == _analystPage) {
      _analystSubscription.openDiscovery();
    }

    setState(() {
      currentPage = previous;
    });

    if (mounted && _pageController.hasClients) {
      _pageController.animateToPage(
        previous,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  /// Hands the flow over to the completion page once the process is saved.
  void _showProcessCompleted() {
    if (!mounted) return;

    setState(() => currentPage = _completedPage);

    if (_pageController.hasClients) {
      _pageController.animateToPage(
        _completedPage,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  /// Leaves the flow for the home screen.
  ///
  /// `true` tells the caller the process was created, which is what makes
  /// home refetch it and reload the chat.
  void _goHome() {
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final floor = widget.skipWelcome ? _segmentPage : _welcomePage;

    // Intercept the system back button / predictive-back gesture so that,
    // while inside this multi-step flow, it steps back one page instead
    // of popping the entire screen. This is what was causing the flow to
    // suddenly exit ("automatic back") right after returning from the
    // Settings permission screen â€” the OS back navigation was reaching
    // this route with nothing to stop it.
    return PopScope(
      canPop: currentPage <= floor,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        // Back on the completion page means the same thing as "Got It":
        // the process is saved, so leave for home rather than re-entering
        // the steps behind it.
        if (currentPage == _completedPage) {
          _goHome();
          return;
        }
        previousPage();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _welcomeScreen(),
              _step1Screen(),
              _step2Screen(),
              _setupSelectionScreen(),
              _analystScreen(),
              _capitalSlotScreen(),
              _step4Screen(),
              _permissionStep1Screen(),
              _permissionStep2Screen(),
              _successScreen(),
              ProcessCompletedScreen(onGotIt: _goHome),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // COMMON PAGE
  // ============================================================

  Widget _page({required Widget child}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = math.max(0.0, constraints.maxHeight - 16);

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: IntrinsicHeight(child: child),
          ),
        );
      },
    );
  }

  // ============================================================
  // WELCOME
  // ============================================================

  Widget _welcomeScreen() {
    return _page(
      child: Column(
        children: [
          const SizedBox(height: 20),
          _zenoLogoImage(),
          const SizedBox(height: 13),
          _logoHero(),
          const SizedBox(height: 5),
          const Text(
            'Trade with a Calm Mind.\nWin with Discipline.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: _Type.screenTitle,
              height: 1.18,
              fontWeight: FontWeight.w800,
              color: ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 11),
          const Text(
            'Set up your Mind Control Trading\n'
            'Process in 7 simple steps.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: _Type.caption, height: 1.35, color: ink),
          ),
          const SizedBox(height: 17),
          _gradientButton(text: 'Define My Process', onTap: nextPage),
          const SizedBox(height: 14),
          _mctCard(),
          const Spacer(),
          _welcomeBottom(),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _zenoLogoImage() {
    return Image.asset(
      'assets/new_logo_zeno_ai.jpg',
      height: 60,
      fit: BoxFit.contain,
    );
  }

  Widget _logoHero() {
    return SizedBox(
      height: 190,
      width: double.infinity,
      child: Image.asset('assets/z_trade.png', fit: BoxFit.contain),
    );
  }

  Widget _mctCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FE),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFFE6E3EF)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFFF0EBFF),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.track_changes_rounded,
              color: purple,
              size: 21,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mind Control Trading (MCT)',
                  style: TextStyle(
                    fontSize: _Type.body,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Discipline  â€¢  Patience  â€¢  Consistency',
                  style: TextStyle(fontSize: _Type.caption, color: grey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _welcomeBottom() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ...List.generate(
          7,
          (index) => Container(
            width: index == 0 ? 8 : 7,
            height: index == 0 ? 8 : 7,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: index == 0 ? purple : const Color(0xFFD9D7E3),
            ),
          ),
        ),
        const SizedBox(width: 58),
        GestureDetector(
          onTap: nextPage,
          child: const Text(
            'Skip',
            style: TextStyle(
              fontSize: _Type.caption,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // STEP 1
  // ============================================================

  Widget _step1Screen() {
    Widget segment(String name, String description, IconData icon) =>
        SetupChoiceCard(
          title: name == 'Equity' ? 'Equity [Stocks]' : name,
          subtitle: description,
          icon: icon,
          selected: tradingSegment == name,
          onTap: () => setState(() {
            if (tradingSegment != name) {
              instrument = null;
              optionTradeType = null;
              _instrumentChoices = null;
            }
            tradingSegment = name;
          }),
        );

    return _referenceStep(
      step: _segmentPage,
      title: 'Trading Segment',
      subtitle: 'Select the segment you want to trade in.',
      onNext: () {
        if (tradingSegment == null) {
          AppToast.showToast('Please select a trading segment');
          return;
        }
        if (_instrumentChoices == null) unawaited(_loadInstruments());
        nextPage();
      },
      content: [
        segment(
          'Equity',
          'Trade shares of listed companies.',
          Icons.candlestick_chart_rounded,
        ),
        segment(
          'Options',
          'Trade options through buying or selling.',
          Icons.multiline_chart_rounded,
        ),
        segment(
          'Futures',
          'Trade futures contracts on indices or stocks.',
          Icons.layers_outlined,
        ),
      ],
    );
  }

  Future<void> _loadInstruments() async {
    final segment = tradingSegment;
    if (segment == null) return;
    setState(() => _instrumentsError = null);

    final result = await widget.instrumentService.fetch(segment);
    // The user may have gone back and picked another segment meanwhile.
    if (!mounted || segment != tradingSegment) return;
    setState(() {
      _instrumentChoices = result.data;
      _instrumentsError = result.ok ? null : result.message;
    });
  }

  void _confirmInstrument() {
    final choices = _instrumentChoices;
    if (choices == null) {
      AppToast.showToast('Please wait for the choices to load');
      return;
    }
    if (choices.optionTradeTypes.isNotEmpty && optionTradeType == null) {
      AppToast.showToast('Please choose how to trade options');
      return;
    }
    if (instrument == null) {
      AppToast.showToast('Please select an instrument');
      return;
    }
    unawaited(
      _analystSubscription.setSelection(
        AnalystSelection(
          segment: tradingSegment!,
          instrument: instrument,
          optionTradeType: optionTradeType,
        ),
      ),
    );
    nextPage();
  }

  /// The instruments, or the loading or error state standing in for them.
  List<Widget> _instrumentList() {
    final choices = _instrumentChoices;
    if (choices == null) {
      final error = _instrumentsError;
      return [
        if (error == null)
          const AnalystLoadingView(message: 'Loading choices…')
        else
          AnalystErrorView(message: error, onRetry: _loadInstruments),
      ];
    }
    return [
      for (final item in choices.instruments)
        _instrumentCard(
          title: item.name,
          selected: instrument == item.name,
          code: item.code,
          onTap: () => setState(() => instrument = item.name),
        ),
    ];
  }

  Widget _step2Screen() {
    if (tradingSegment == 'Options') {
      final types = _instrumentChoices?.optionTradeTypes ?? const [];
      return _referenceStep(
        step: _instrumentPage,
        title: 'Options Trading',
        subtitle: 'Choose how you want to trade options.',
        stickyNext: true,
        onNext: _confirmInstrument,
        content: [
          for (final type in types)
            SetupChoiceCard(
              title: type.name,
              subtitle: type.description,
              icon: type.code == OptionTradeType.selling
                  ? Icons.trending_down_rounded
                  : Icons.trending_up_rounded,
              selected: optionTradeType == type.code,
              // Options has no instrument; the process holds the type's name.
              onTap: () => setState(() {
                optionTradeType = type.code;
                instrument = type.name;
              }),
            ),
          if (types.isEmpty) ..._instrumentList(),
        ],
      );
    }
    return _normalStep(
      step: _instrumentPage,
      title: 'Select Instrument',
      subtitle: 'Choose the index you want to trade',
      onNext: _confirmInstrument,
      content: [
        ..._instrumentList(),
        const Spacer(),
        _masterInstrumentCard(),
        const SizedBox(height: 12),
      ],
    );
  }

  // ============================================================
  // STEP 3 â€” TRADING CAPITAL & RULES
  // ============================================================

  static const Color _referencePurple = Color(0xFF5124FF);
  static const LinearGradient _referenceGradient = LinearGradient(
    colors: [Color(0xFF4D22F3), Color(0xFF973AF4)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  /// Shared layout for the setup pages with a gradient Next button.
  Widget _referenceStep({
    required int step,
    required String title,
    required String subtitle,
    required List<Widget> content,
    bool capital = false,
    bool stickyNext = false,
    VoidCallback? onNext,
  }) {
    final isChoice = step == _segmentPage || step == _instrumentPage;
    return Theme(
      data: Theme.of(context).copyWith(
        textTheme: Theme.of(context).textTheme.apply(fontFamily: 'Roboto'),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Roboto', color: ink),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stepChildren = <Widget>[
              _header(step, reference: true),
              SizedBox(height: capital ? 26 : 24),
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: capital ? 23 : 21,
                  fontWeight: FontWeight.w600,
                  color: ink,
                  height: 1.2,
                  letterSpacing: -0.4,
                ),
              ),
              SizedBox(height: capital ? 8 : 7),
              Text(
                subtitle,
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: capital ? 15 : 13,
                  height: capital ? 1.5 : 1.35,
                  color: ink,
                ),
              ),
              SizedBox(height: capital ? 25 : 17),
              ...content,
            ];

            final nextButton = Container(
              height: capital || isChoice ? 48 : 44,
              decoration: BoxDecoration(
                gradient: _referenceGradient,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: onNext ?? nextPage,
                  child: Center(
                    child: Text(
                      'Next',
                      style: TextStyle(
                        fontFamily: 'Roboto',
                        color: Colors.white,
                        fontSize: capital ? 17 : 16,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
            );

            if (stickyNext) {
              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: stepChildren,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                    child: nextButton,
                  ),
                ],
              );
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: math.max(0, constraints.maxHeight - 22),
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [...stepChildren, const Spacer(), nextButton],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _setupSelectionScreen() {
    return _referenceStep(
      step: _setupPage,
      title: 'Select Trading Setup',
      subtitle: 'Choose how you want to get your trade setups',
      stickyNext: true,
      content: [
        _setupOptionCard(
          setup: _TradingSetup.zenoSignals,
          title: 'Follow Zeno AI Signals',
          subtitle: 'Trade ready setups by Registered Analyst',
          icon: Icons.bar_chart_rounded,
          features: const [
            'Pre-defined, researched setups',
            'Clear entry, exit and stop loss levels',
            'Backed by Registered Analyst',
            'Designed for disciplined trading',
          ],
        ),
        const SizedBox(height: 12),
        _setupOptionCard(
          setup: _TradingSetup.custom,
          title: 'Create My Own Setup',
          subtitle: 'Create a setup using your own indicators',
          icon: Icons.edit_outlined,
          features: const [
            'Choose and customize your own indicators',
            'Indicators will decide your entry, stop loss and target',
            'Define your own rules and conditions',
            'Ideal for advanced traders',
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF7F5FE),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE8FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.lightbulb_outline_rounded,
                  color: _referencePurple,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recommended for Most Traders',
                      style: TextStyle(
                        color: Color(0xFF5124FF),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'To build discipline and consistency, we recommend using Zeno AI signals by Registered Analyst.',
                      style: TextStyle(
                        color: Color(0xFF6C697D),
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _setupOptionCard({
    required _TradingSetup setup,
    required String title,
    required String subtitle,
    required IconData icon,
    required List<String> features,
  }) {
    final selected = _tradingSetup == setup;
    final cardContent = Material(
      color: selected ? const Color(0xFFFAF7FE) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: selected
            ? const BorderSide(color: _referencePurple, width: 1.5)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _tradingSetup = setup),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: selected ? _referenceGradient : null,
                      color: selected ? null : const Color(0xFFEDE8FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      icon,
                      size: 24,
                      color: selected ? Colors.white : _referencePurple,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: Color(0xFF7A798A),
                            fontSize: 12.5,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: selected
                        ? _referencePurple
                        : const Color(0xFFCCCAD8),
                    size: 21,
                  ),
                ],
              ),
              if (setup == _TradingSetup.zenoSignals) ...[
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4.5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD4F5E4),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const Icon(
                              Icons.verified_user_rounded,
                              color: Color(0xFF0E874E),
                              size: 15,
                            ),
                          ],
                        ),
                        const SizedBox(width: 5),
                        const Text(
                          'Registered Analyst',
                          style: TextStyle(
                            color: Color(0xFF0E7A46),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              for (final feature in features)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3.5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: selected
                            ? _referencePurple
                            : const Color(0xFFCCCAD8),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          feature,
                          style: TextStyle(
                            color: selected
                                ? const Color(0xFF565466)
                                : const Color(0xFF8E8D9E),
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: selected
          ? cardContent
          : CustomPaint(
              foregroundPainter: const _DottedBorderPainter(
                color: Color(0xFFCCCAD8),
                radius: 10,
                strokeWidth: 1.2,
                dashLength: 4.0,
                gapLength: 3.5,
              ),
              child: cardContent,
            ),
    );
  }

  // ============================================================
  // STEP 4 â€” ANALYST SUBSCRIPTION
  // ============================================================

  Widget _analystScreen() {
    return AnalystSubscriptionStep(
      controller: _analystSubscription,
      stepIndex: _analystPage,
      stepTotal: _visibleStepCount,
      onBack: previousPage,
      onCompleted: nextPage,
    );
  }

  /// The page sitting in the capital slot. While the capital step is hidden
  /// the Zeno path skips straight past it, so the slot renders nothing.
  Widget _capitalSlotScreen() {
    if (_skipCapitalPage) return const SizedBox.shrink();
    return _followsZenoSignals ? _zenoCapitalScreen() : _step3Screen();
  }

  Widget _zenoCapitalScreen() {
    return _referenceStep(
      step: _capitalPage,
      capital: true,
      title: 'Trading Capital',
      subtitle:
          'Enter your trading capital to get started with Zeno AI signals.',
      onNext: () {
        if (!isCapitalValid) {
          AppToast.showToast(capitalErrorText!);
          return;
        }
        _capitalFocusNode.unfocus();
        nextPage();
      },
      content: [
        const Text(
          'Trading Capital',
          style: TextStyle(
            color: ink,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        _capitalField(signalStyle: true),
        if (tradingCapital > 0 && capitalErrorText != null) ...[
          const SizedBox(height: 5),
          Text(
            capitalErrorText!,
            style: const TextStyle(color: red, fontSize: _Type.caption),
          ),
        ],
        const SizedBox(height: 12),
        _wordsCard(signalStyle: true),
        const SizedBox(height: 16),
        _setupInfoCard(
          icon: Icons.bar_chart_rounded,
          title: 'Risk Management',
          description:
              'When you follow Zeno AI signals, the maximum risk '
              'per day is set to 2% of your capital.',
          footer: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Max Risk per Day (2% of Capital)',
                        style: TextStyle(
                          color: ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '\u20b9${_formatIndianNumber(maxRiskPerTrade)}',
                      style: const TextStyle(
                        color: green,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Icon(Icons.lock_rounded, color: _referencePurple, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'This is pre-defined to protect your '
                      'capital and help you trade with discipline.',
                      style: TextStyle(
                        color: Color(0xFF898A95),
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _setupInfoCard(
          icon: Icons.check_rounded,
          title: 'Trade with discipline. Stay consistent.',
          description:
              'Zeno AI automatically manages position sizing based '
              'on your capital and a maximum 2% daily risk.',
          positive: true,
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _setupInfoCard({
    required IconData icon,
    required String title,
    required String description,
    bool positive = false,
    bool compact = false,
    Widget? footer,
  }) {
    final accent = positive ? green : _referencePurple;
    return Container(
      padding: EdgeInsets.all(compact ? 12 : 15),
      decoration: BoxDecoration(
        color: positive
            ? const Color(0xFFF2FBF8)
            : (compact ? const Color(0xFFF7F4FF) : const Color(0xFFF9F8FE)),
        border: compact || positive
            ? null
            : Border.all(color: const Color(0xFFEEECF2)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: compact ? 34 : (positive ? 28 : 42),
                height: compact ? 34 : (positive ? 28 : 42),
                decoration: BoxDecoration(
                  color: positive ? green : const Color(0xFFEEE8FF),
                  borderRadius: BorderRadius.circular(compact ? 9 : 10),
                ),
                child: Icon(
                  icon,
                  color: positive ? Colors.white : accent,
                  size: compact ? 23 : 27,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: positive
                            ? green
                            : (compact ? _referencePurple : ink),
                        fontSize: compact ? 11 : 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      style: TextStyle(
                        color: compact
                            ? const Color(0xFF777683)
                            : const Color(0xFF898A95),
                        fontSize: compact ? 10 : 13,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (footer != null) ...[const SizedBox(height: 16), footer],
        ],
      ),
    );
  }

  Widget _step3Screen() {
    return _normalStep(
      step: _capitalPage,
      title: _hideCapitalStep ? 'Trading Rules' : 'Trading Capital & Rules',
      subtitle: _hideCapitalStep
          ? 'Set your trading discipline'
          : 'Set your capital and trading discipline',
      onNext: () {
        if (!_hideCapitalStep) {
          if (tradingCapital <= 0) {
            AppToast.showToast('Please enter your trading capital');
            return;
          }
          if (tradingCapital < minCapital) {
            AppToast.showToast(
              'Minimum capital is â‚¹${_formatIndianNumber(minCapital)}',
            );
            return;
          }
          if (tradingCapital > maxCapital) {
            AppToast.showToast(
              'Maximum capital is â‚¹${_formatIndianNumber(maxCapital)}',
            );
            return;
          }
        }
        if (_effectiveTradesPerDay == null) {
          AppToast.showToast('Please select trades per day (1 or 2 trades)');
          return;
        }
        if (marketEntryTimeOfDay == null) {
          AppToast.showToast('Please select market entry time');
          return;
        }
        nextPage();
      },
      content: [
        if (!_hideCapitalStep) ...[
          const Text(
            'Trading Capital',
            style: TextStyle(
              fontSize: _Type.body,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          const SizedBox(height: 6),
          _capitalField(),
          if (capitalErrorText != null) ...[
            const SizedBox(height: 5),
            Text(
              capitalErrorText!,
              style: const TextStyle(
                fontSize: _Type.caption,
                fontWeight: FontWeight.w600,
                color: red,
              ),
            ),
          ],
          const SizedBox(height: 8),
          _wordsCard(),
          const SizedBox(height: 13),
        ],
        _tradingPlanCard(),
        if (tradesPerDay == 2) ...[
          const SizedBox(height: 9),
          _twoTradesWarningCard(),
        ],
        const SizedBox(height: 10),
        _marketTimeField(),
        const SizedBox(height: 9),
        _smartRuleCard(),
      ],
    );
  }

  Widget _capitalField({bool signalStyle = false}) {
    final hasError =
        capitalErrorText != null && (!signalStyle || tradingCapital > 0);

    return Container(
      height: signalStyle ? 49 : 46,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: hasError
              ? red
              : (signalStyle || _isCapitalEditable
                    ? purple
                    : const Color(0xFFD5D2E1)),
          width: hasError || _isCapitalEditable ? 1.2 : 1,
        ),
      ),
      child: Row(
        children: [
          Text(
            'â‚¹',
            style: TextStyle(
              fontSize: _Type.value,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: TextField(
              controller: _capitalController,
              focusNode: _capitalFocusNode,
              readOnly: !_isCapitalEditable,
              showCursor: _isCapitalEditable,
              keyboardType: const TextInputType.numberWithOptions(
                signed: false,
                decimal: false,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                _IndianCurrencyInputFormatter(max: maxCapital),
              ],
              style: TextStyle(
                fontFamily: signalStyle ? 'Roboto' : null,
                fontSize: signalStyle ? 18 : _Type.value,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                hintText: '0',
              ),
              onChanged: _onCapitalChanged,
              onTap: () {
                if (!_isCapitalEditable) {
                  setState(() => _isCapitalEditable = true);
                  _capitalController.selection = TextSelection.collapsed(
                    offset: _capitalController.text.length,
                  );
                }
              },
              onEditingComplete: () {
                setState(() => _isCapitalEditable = false);
                _capitalFocusNode.unfocus();
              },
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_isCapitalEditable) {
                // Confirm and exit edit mode â€” this used to just re-enter
                // edit mode every time, so the "done" check icon never
                // actually finished editing.
                setState(() => _isCapitalEditable = false);
                _capitalFocusNode.unfocus();
              } else {
                setState(() => _isCapitalEditable = true);
                _capitalFocusNode.requestFocus();
                _capitalController.selection = TextSelection.collapsed(
                  offset: _capitalController.text.length,
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                (_isCapitalEditable || (signalStyle && isCapitalValid))
                    ? Icons.check_circle_rounded
                    : Icons.edit_outlined,
                size: signalStyle ? 21 : 16,
                color: _isCapitalEditable || (signalStyle && isCapitalValid)
                    ? green
                    : ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onCapitalChanged(String formattedValue) {
    final digitsOnly = formattedValue.replaceAll(RegExp(r'[^0-9]'), '');
    final parsed = digitsOnly.isEmpty ? 0 : int.parse(digitsOnly);
    setState(() => tradingCapital = parsed);
  }

  Widget _wordsCard({bool signalStyle = false}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: 11,
        vertical: signalStyle ? 10 : 8,
      ),
      decoration: BoxDecoration(
        color: lightGreen,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFD7EEE4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'In words:',
            style: TextStyle(
              fontSize: signalStyle ? 11 : _Type.micro,
              color: grey,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            capitalInWords,
            style: TextStyle(
              fontSize: signalStyle ? 14 : _Type.body,
              fontWeight: FontWeight.w700,
              color: Color(0xFF285B4A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tradingPlanCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FE),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE6E3EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your Trading Plan',
            style: TextStyle(
              fontSize: _Type.body,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Number of Trades per Day',
                  style: TextStyle(
                    fontSize: _Type.caption,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
              _tradeButton(1),
              const SizedBox(width: 5),
              _tradeButton(2),
            ],
          ),
          // Derived from the trading capital, so it stays out while the
          // capital step is hidden and the amount is a fixed placeholder.
          if (!_hideCapitalStep) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Max Risk per Trade (2% of Capital)',
                    style: TextStyle(
                      fontSize: _Type.caption,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
                Text(
                  'â‚¹${_formatIndianNumber(maxRiskPerTrade)}',
                  style: const TextStyle(
                    fontSize: _Type.value,
                    fontWeight: FontWeight.w800,
                    color: green,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Market Entry From',
                  style: TextStyle(
                    fontSize: _Type.caption,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
              Text(
                marketEntryTimeOfDay != null
                    ? marketEntryTimeOfDay!.format(context)
                    : '--:--',
                style: TextStyle(
                  fontSize: _Type.value,
                  fontWeight: FontWeight.w800,
                  color: marketEntryTimeOfDay != null ? green : grey,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.access_time_rounded, color: green, size: 12),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tradeButton(int value) {
    final selected = tradesPerDay == value;

    return GestureDetector(
      onTap: () => setState(() => tradesPerDay = value),
      child: Container(
        width: 39,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? purple : Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: selected ? purple : const Color(0xFFE0DDE8),
          ),
        ),
        child: Text(
          '$value',
          style: TextStyle(
            fontSize: _Type.caption,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : ink,
          ),
        ),
      ),
    );
  }

  Widget _twoTradesWarningCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6EC),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFFBE3C4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: const Color(0xFFFCE7CB),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFFB4700A),
              size: 14,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'A second trade raises the risk of overtrading and '
              'revenge trading. Only take it if your first trade '
              'followed your plan exactly.',
              style: TextStyle(
                fontSize: _Type.caption,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: Color(0xFF8A5A0A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _marketTimeField() {
    return GestureDetector(
      onTap: _pickMarketTime,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: const Color(0xFFD5D2E1)),
        ),
        child: Row(
          children: [
            const Icon(Icons.access_time_rounded, color: purple, size: 18),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Market Entry Time',
                style: TextStyle(
                  fontSize: _Type.body,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
            ),
            Text(
              marketEntryTimeOfDay != null
                  ? marketEntryTimeOfDay!.format(context)
                  : 'Select Time',
              style: TextStyle(
                fontSize: _Type.value,
                fontWeight: FontWeight.w700,
                color: marketEntryTimeOfDay != null ? ink : grey,
              ),
            ),
            const SizedBox(width: 5),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 17),
          ],
        ),
      ),
    );
  }

  Widget _smartRuleCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: lightGreen,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: green,
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(Icons.check, color: Colors.white, size: 14),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Smart rule: Trade only with 2% risk.\n'
              'Protect capital. Build consistency.',
              style: TextStyle(
                fontSize: _Type.caption,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: Color(0xFF285B4A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickMarketTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: marketEntryTimeOfDay ?? const TimeOfDay(hour: 9, minute: 15),
    );

    if (picked == null) return;
    setState(() => marketEntryTimeOfDay = picked);
  }

  // ============================================================
  // STEP 4
  // ============================================================

  Widget _step4Screen() {
    return _normalStep(
      step: _brokerPage,
      title: 'Select Your Broker App',
      subtitle:
          'Choose the trading app you use. Zeno AI will monitor '
          'only this app to help you stay focused and disciplined.',
      onNext: () {
        if (brokerage == null) {
          AppToast.showToast('Please select your trading broker app');
          return;
        }
        nextPage();
      },
      content: [
        _brokerGrid(),
        const SizedBox(height: 14),
        _buildMyBrokerNotListedButton(),
      ],
    );
  }

  // ============================================================
  // PERMISSION STEP 1 â€” Display over other apps
  // ============================================================

  Widget _permissionStep1Screen() {
    return _permissionPageLayout(
      key: const ValueKey('perm1'),
      step: _overlayPermissionPage,
      title: 'Enable Permission 1',
      subtitle: '[ Display over the Top ]',
      description:
          'This permission helps Zeno AI stay visible during live market hours and guide you to stay disciplined.',
      illustration: _permissionIllustration(asset: 'assets/trade-phonne.png'),
      bottom: _psychologicalTraps(),
      granted: _hasOverlay,
      onEnable: _requestOverlayPermission,
    );
  }

  Widget _permissionPageLayout({
    required Key key,
    required int step,
    required String title,
    required String subtitle,
    required String description,
    required Widget illustration,
    required Widget bottom,
    required bool granted,
    required VoidCallback onEnable,
  }) {
    return _page(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(step),
          const SizedBox(height: 18),
          Center(
            child: Column(
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: _Type.screenTitle,
                    fontWeight: FontWeight.w800,
                    color: ink,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: _Type.cardTitle,
                    fontWeight: FontWeight.w700,
                    color: purple,
                  ),
                ),
                const SizedBox(height: 14),
                illustration,
                const SizedBox(height: 14),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: _Type.caption,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: grey,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          bottom,
          const Spacer(),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: Opacity(
              opacity: _permissionBusy ? 0.6 : 1,
              child: Container(
                decoration: BoxDecoration(
                  gradient: primaryGradient,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _permissionBusy
                        ? null
                        : (granted ? nextPage : onEnable),
                    child: Center(
                      child: _permissionBusy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              granted
                                  ? 'Permission Granted'
                                  : 'Enable Permission',
                              style: const TextStyle(
                                fontSize: _Type.buttonLabel,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: nextPage,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: 16),
                child: Text(
                  "I'll do this later",
                  style: TextStyle(
                    fontSize: _Type.label,
                    fontWeight: FontWeight.w600,
                    color: purple,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _permissionIllustration({required String asset}) {
    return SizedBox(
      height: 142,
      width: double.infinity,
      child: Image.asset(asset, fit: BoxFit.contain),
    );
  }

  Widget _psychologicalTraps() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'It protects you from psychological traps:',
            style: TextStyle(
              fontSize: _Type.label,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ),
        _trapRow(
          icon: Icons.access_time_filled_rounded,
          iconBg: purple,
          title: 'FOMO (Before the Trade)',
        ),
        const SizedBox(height: 8),
        _trapRow(
          icon: Icons.favorite_rounded,
          iconBg: const Color(0xFFFF9F4A),
          title: 'Fear & Greed (During the Trade)',
        ),
        const SizedBox(height: 8),
        _trapRow(
          icon: Icons.replay_rounded,
          iconBg: const Color(0xFFFF4A7D),
          title: 'Revenge Trading (After the Outcome)',
        ),
      ],
    );
  }

  Widget _trapRow({
    required IconData icon,
    required Color iconBg,
    required String title,
  }) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, color: Colors.white, size: 15),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: _Type.label,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // PERMISSION STEP 2 â€” Package usage stats
  // ============================================================

  Widget _permissionStep2Screen() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: _header(_usagePermissionPage),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 14),
                const Center(
                  child: Text(
                    'Enable Usage Access',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Top Phone & Floating Notification Graphic
                _buildUsageGraphic(),
                const SizedBox(height: 14),
                // "Why we need this" card
                _buildWhyWeNeedThisCard(),
                const SizedBox(height: 16),
                // "â”€â”€ What we track â”€â”€"
                _buildWhatWeTrackSection(),
                const SizedBox(height: 16),
                // "âœ¦ This helps Zeno AI provide"
                _buildThisHelpsZenoProvideSection(),
                const SizedBox(height: 14),
                // "Your privacy is important" card
                _buildPrivacyCard(),
                const SizedBox(height: 18),
                const Text(
                  "You're in control. You can change this anytime in Settings.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: grey),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: border)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Primary button: Enable Permission
              SizedBox(
                width: double.infinity,
                height: 48,
                child: Opacity(
                  opacity: _permissionBusy ? 0.6 : 1,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: primaryGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _permissionBusy
                            ? null
                            : (_hasUsage ? nextPage : _requestUsagePermission),
                        child: Center(
                          child: _permissionBusy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _hasUsage
                                      ? 'Permission Granted'
                                      : 'Enable Permission',
                                  style: const TextStyle(
                                    fontSize: _Type.buttonLabel,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Secondary button: I'll do this later
              Center(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: nextPage,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4, horizontal: 16),
                    child: Text(
                      'Not Now',
                      style: TextStyle(
                        fontSize: _Type.label,
                        fontWeight: FontWeight.w600,
                        color: purple,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildUsageGraphic() {
    return Center(
      child: Container(
        width: double.infinity,
        height: 130,
        decoration: BoxDecoration(
          color: const Color(0xFFF3EEFF),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Phone top silhouette
            Positioned(
              top: 8,
              child: Container(
                width: 140,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0xFF321E6A),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                  border: Border.all(color: const Color(0xFF4C309B), width: 2),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    margin: const EdgeInsets.only(top: 4),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1045),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
            // Floating notification glass card
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE5DBFF), width: 1.5),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x187C3AED),
                    blurRadius: 16,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: primaryGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.bolt_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Zeno AI',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                        Text(
                          'Stay Focused.\nFollow Your Process.',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                            color: grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWhyWeNeedThisCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F6FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEDE5FF)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              color: Color(0xFFEDE5FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.security_rounded, color: purple, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Why we need this',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 3),
                RichText(
                  text: const TextSpan(
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: Color(0xFF3A3A4A),
                    ),
                    children: [
                      TextSpan(
                        text:
                            'Zeno AI uses app-usage information from your selected trading apps to ',
                      ),
                      TextSpan(
                        text: 'understand your behavior during active trading.',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWhatWeTrackSection() {
    return Column(
      children: [
        const Row(
          children: [
            Expanded(child: Divider(color: Color(0xFFE7E3F0), thickness: 1)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'What we track',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: purple,
                ),
              ),
            ),
            Expanded(child: Divider(color: Color(0xFFE7E3F0), thickness: 1)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildTrackMiniCard(
                icon: Icons.stay_current_portrait_rounded,
                title: 'Active App',
                desc: 'Which trading app is active',
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _buildTrackMiniCard(
                icon: Icons.exit_to_app_rounded,
                title: 'App Activity',
                desc: 'When the app is opened or closed',
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _buildTrackMiniCard(
                icon: Icons.timer_outlined,
                title: 'Time Spent',
                desc: 'How long you stay active in the app',
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _buildTrackMiniCard(
                icon: Icons.auto_graph_rounded,
                title: 'Insights',
                desc: 'Patterns that help improve discipline',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTrackMiniCard({
    required IconData icon,
    required String title,
    required String desc,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FD),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFEBE7F3)),
      ),
      child: Column(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              color: Color(0xFFF3EEFF),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: purple, size: 17),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            desc,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              height: 1.25,
              fontWeight: FontWeight.w500,
              color: Color(0xFF6B6B7B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThisHelpsZenoProvideSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: purple, size: 16),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'This helps Zeno AI provide',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildHelpRowCard(
          icon: Icons.assignment_turned_in_outlined,
          title: 'Process Discipline',
          subtitle: 'See how well you follow your trading process.',
        ),
        const SizedBox(height: 6),
        _buildHelpRowCard(
          icon: Icons.psychology_outlined,
          title: 'Behavioral Insights',
          subtitle: 'Understand patterns in your trading behavior.',
        ),
        const SizedBox(height: 6),
        _buildHelpRowCard(
          icon: Icons.track_changes_rounded,
          title: 'Focused Sessions',
          subtitle: 'Track your focus and session quality.',
        ),
        const SizedBox(height: 6),
        _buildHelpRowCard(
          icon: Icons.trending_up_rounded,
          title: 'Better Decisions',
          subtitle: 'Get insights to build stronger trading habits.',
        ),
      ],
    );
  }

  Widget _buildHelpRowCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFEDE9FE)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x067C3AED),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: const Color(0xFFF3EEFF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: purple, size: 17),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF6B6B7B),
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: Color(0xFFA59DB8),
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF7FE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEBE3FB)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              color: Color(0xFFEDE5FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.shield_rounded, color: purple, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your privacy is important',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 3),
                RichText(
                  text: const TextSpan(
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: Color(0xFF3A3A4A),
                    ),
                    children: [
                      TextSpan(text: 'We use this information '),
                      TextSpan(
                        text: 'only',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                      TextSpan(
                        text:
                            ' for trading-session and discipline features. We do not access the content of your apps, messages, passwords, or financial account details.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SUCCESS
  // ============================================================

  Widget _successScreen() {
    return _page(
      child: Column(
        children: [
          const SizedBox(height: 8),
          SizedBox(
            height: 105,
            width: double.infinity,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ..._confetti(),
                Container(
                  width: 68,
                  height: 68,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: [purple, violet]),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 43,
                  ),
                ),
              ],
            ),
          ),
          const Text(
            "You're All Set!",
            style: TextStyle(
              fontSize: _Type.heading,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Your Mind Control Trading Process\n'
            'is ready to go.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: _Type.label, height: 1.4, color: grey),
          ),
          const SizedBox(height: 15),
          _successItem('Discipline is your edge', Icons.shield_rounded),
          _successItem('Process is your protection', Icons.shield_rounded),
          _successItem('Consistency is your strength', Icons.shield_rounded),
          _successItem('Patience is your power', Icons.radio_button_checked),
          const SizedBox(height: 12),
          Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => termsAccepted = !termsAccepted),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 19,
                      height: 19,
                      decoration: BoxDecoration(
                        color: termsAccepted ? purple : Colors.white,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: termsAccepted
                              ? purple
                              : const Color(0xFFAAA7B5),
                        ),
                      ),
                      child: termsAccepted
                          ? const Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 13,
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'I agree to ',
                      style: TextStyle(fontSize: _Type.label, color: ink),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: AppUrlLauncher.openRiskDisclosure,
                child: const Text(
                  'Risk Disclosure',
                  style: TextStyle(
                    fontSize: _Type.label,
                    fontWeight: FontWeight.w700,
                    color: purple,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _gradientButton(
            text: _isSubmitting ? 'SETTING UP...' : 'SET UP MY PROCESS 🚀',
            onTap: () {
              if (_isSubmitting) return;
              if (tradingSegment == null) {
                AppToast.showToast('Please select a trading segment');
                return;
              }
              if (instrument == null) {
                AppToast.showToast('Please select an instrument');
                return;
              }
              if (tradingCapital < minCapital) {
                AppToast.showToast(
                  'Minimum capital is â‚¹${_formatIndianNumber(minCapital)}',
                );
                return;
              }
              if (_effectiveTradesPerDay == null) {
                AppToast.showToast('Please select trades per day');
                return;
              }
              if (brokerage == null) {
                AppToast.showToast('Please select your broking app');
                return;
              }
              if (!termsAccepted) {
                AppToast.showToast('Please agree to the Risk Disclosure');
                return;
              }
              _completeSetup();
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _confetti() {
    const positions = [
      Offset(-75, -28),
      Offset(-57, 18),
      Offset(-42, -43),
      Offset(-22, 39),
      Offset(20, -45),
      Offset(38, 38),
      Offset(58, -29),
      Offset(76, 19),
      Offset(-84, 0),
      Offset(84, 0),
      Offset(48, 7),
      Offset(-49, -7),
    ];

    const colors = [purple, violet, Color(0xFF8AE1C5), Color(0xFFD7B1FF)];

    return List.generate(positions.length, (index) {
      return Align(
        alignment: Alignment.center,
        child: Transform.translate(
          offset: Offset(positions[index].dx, positions[index].dy),
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: colors[index % colors.length],
              shape: BoxShape.circle,
            ),
          ),
        ),
      );
    });
  }

  Widget _successItem(String text, IconData icon) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F7FE),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: purple, size: 15),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(
              fontSize: _Type.label,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SAVE SETUP
  // ============================================================

  // ------------------------------------------------- broker grid (Karannn)

  Widget _brokerGrid() {
    final apiApps = Get.isRegistered<TradingAppsService>()
        ? Get.find<TradingAppsService>().apps.map(
            (a) => (name: a.name, packageName: a.packageName),
          )
        : const <({String name, String packageName})>[];

    return BrokerGrid(
      brokers: effectiveBrokerList(apiApps),
      selectedPackageName: brokerPackageForName(brokerage),
      onSelected: _onBrokerSelected,
    );
  }

  /// Selection side effects are unchanged from the previous picker.
  Future<void> _onBrokerSelected(BrokerItem item) async {
    setState(() => brokerage = item.name);
    await _prefs.saveSelectedPackage(
      userId: widget.userId,
      packageName: item.packageName,
    );
    if (Platform.isAndroid) {
      await _blockService.saveUserIdForOverlay(widget.userId);
      await _blockService.blockApp(item.packageName);
    }
  }

  Widget _buildMyBrokerNotListedButton() {
    return InkWell(
      onTap: () => _showUnsupportedBrokerDialog(context),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F3FF),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 26,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: const Color(0xFF1E1B4B), width: 1.5),
              ),
              child: const Center(
                child: Icon(
                  Icons.more_horiz,
                  color: Color(0xFF1E1B4B),
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Text(
                'My broker is not listed',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E1B4B),
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF1E1B4B),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  void _showUnsupportedBrokerDialog(BuildContext context) {
    showAppDialog<void>(
      context: context,
      builder: (context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 26,
            vertical: 24,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEDE8FF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.account_balance_rounded,
                    color: Color(0xFF6338F1),
                    size: 36,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Currently we support\nonly selected brokers',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111827),
                    height: 1.25,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'You can create your trading account\non one of these apps and then come\nback on Zeno AI to start\nMind Control Trading.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFF6B7280),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6338F1),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Got It',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _completeSetup() async {
    if (_isSubmitting) return;
    if (!isCapitalValid ||
        tradingSegment == null ||
        instrument == null ||
        brokerage == null ||
        _effectiveTradesPerDay == null ||
        marketEntryTimeOfDay == null) {
      return;
    }

    setState(() => _isSubmitting = true);

    final formattedEntryTime = marketEntryTimeOfDay!.format(context);
    final storage = GetStorage();
    final brokerPkg = brokerPackageForName(brokerage);

    if (Platform.isAndroid && (_hasOverlay || _hasUsage)) {
      await _prefs.saveSelectedPackage(
        userId: widget.userId,
        packageName: brokerPkg,
      );
      await _blockService.saveUserIdForOverlay(widget.userId);
      await _blockService.blockApp(brokerPkg);
      await applyAndroidTradingAppBlock(explicitUserId: widget.userId);
    }

    await storage.write('mct_setup_completed_${widget.userId}', true);
    await storage.write('mct_trading_segment_${widget.userId}', tradingSegment);
    await storage.write('mct_instrument_${widget.userId}', instrument);
    await storage.write('mct_brokerage_${widget.userId}', brokerage);
    await storage.write(
      'mct_trades_per_day_${widget.userId}',
      _effectiveTradesPerDay,
    );
    await storage.write(
      'mct_trading_setup_${widget.userId}',
      _followsZenoSignals ? 'zeno_signals' : 'custom',
    );
    await storage.write('mct_trading_capital_${widget.userId}', tradingCapital);
    await storage.write(
      'mct_max_risk_per_trade_${widget.userId}',
      maxRiskPerTrade,
    );
    await storage.write(
      'mct_market_entry_time_${widget.userId}',
      formattedEntryTime,
    );

    final apiService = Get.isRegistered<ApiService>()
        ? Get.find<ApiService>()
        : Get.put(ApiService());

    // The backend derives analyst + package from the active subscriptions.
    // One or two ids go over as a single comma-separated field.
    final analystSubscriptionIds = _analystSubscription.activeSubscriptionIds;

    final fields = <String, String>{
      'user_id': widget.userId,
      if (analystSubscriptionIds.isNotEmpty)
        'analyst_subscription_ids': analystSubscriptionIds.join(','),
      'trading_segment': (tradingSegment ?? 'options').toLowerCase(),
      // Always sent, including alongside analysts. The base type and the
      // analyst selection are independent server side: the retired
      // `analyst_subscription` type is gone, so leaving this out no longer
      // lets the backend derive it from the linked subscriptions.
      'trading_setup_type': _followsZenoSignals
          ? 'zeno_ai_signals'
          : 'own_setup',
      'instrument': instrument ?? 'NIFTY 50',
      if (optionTradeType != null) 'option_trade_type': optionTradeType!,
      'trading_capital': tradingCapital.toString(),
      'trades_per_day': (_effectiveTradesPerDay ?? 1).toString(),
      'max_risk_percent': '2',
      'market_entry_time': formattedEntryTime,
      'broking_app': brokingAppKeyForName(brokerage),
      'permission_overlay_enabled': _hasOverlay ? '1' : '0',
      'permission_usage_stats_enabled': _hasUsage ? '1' : '0',
      'terms_accepted': termsAccepted ? '1' : '0',
    };

    try {
      final response = await apiService.postFormData(
        ApiUrl.processSetup,
        fields,
      );

      final responseData = response.data;
      final responsePayload = responseData is Map
          ? responseData['payload']
          : null;
      final createdProcessId = responsePayload is Map
          ? responsePayload['id']?.toString()
          : null;
      unawaited(
        AppDiagnosticLogger.logProcessStatus(
          source: 'process/setup',
          userId: widget.userId,
          processCreated: response.isSuccess,
          processId: createdProcessId,
          processOverlaySetting: fields['permission_overlay_enabled'],
          processUsageStatsSetting: fields['permission_usage_stats_enabled'],
        ),
      );

      if (!response.isSuccess) {
        AppToast.showToast(response.errorMessage ?? 'Process saved');
      }
    } catch (e) {
      unawaited(
        AppDiagnosticLogger.logProcessStatus(
          source: 'process/setup',
          userId: widget.userId,
          processCreated: false,
          processOverlaySetting: fields['permission_overlay_enabled'],
          processUsageStatsSetting: fields['permission_usage_stats_enabled'],
        ),
      );
      AppToast.showToast('Process setup saved');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
        // The flow used to pop straight back to home here. It now ends on
        // the completion page, which leaves for home the same way â€” with
        // `true` â€” once the user taps "Got It".
        _showProcessCompleted();
      }
    }
  }

  // ============================================================
  // NORMAL STEP
  // ============================================================

  Widget _normalStep({
    required int step,
    required String title,
    required String subtitle,
    required List<Widget> content,
    VoidCallback? onNext,
  }) {
    return _page(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(step),
          const SizedBox(height: 21),
          Text(
            title,
            style: const TextStyle(
              fontSize: _Type.screenTitle,
              fontWeight: FontWeight.w800,
              color: ink,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: _Type.screenSubtitle,
              height: 1.35,
              color: ink,
            ),
          ),
          const SizedBox(height: 20),
          ...content,
          const Spacer(),
          _gradientButton(text: 'Next', onTap: onNext ?? nextPage),
          const SizedBox(height: 2),
        ],
      ),
    );
  }

  Widget _header(int step, {bool reference = false}) {
    return SetupStepHeader(
      step: SetupFlowStep(_displayStep(step), total: _visibleStepCount),
      onBack: previousPage,
      accent: reference ? _referencePurple : purple,
      titleStyle: TextStyle(
        fontFamily: reference ? 'Roboto' : null,
        fontSize: reference ? 16 : _Type.sectionTitle,
        fontWeight: reference ? FontWeight.w500 : FontWeight.w700,
        color: ink,
      ),
    );
  }

  Widget _instrumentCard({
    required String title,
    required bool selected,
    required String code,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 50,
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFBF8FF) : Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? purple : border,
            width: selected ? 1.1 : 1,
          ),
        ),
        child: Row(
          children: [
            _instrumentIcon(code),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: _Type.label,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? purple : const Color(0xFF85838F),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  Widget _instrumentIcon(String code) {
    if (code == 'NIFTY50') {
      return Container(
        width: 25,
        height: 25,
        decoration: const BoxDecoration(
          color: Color(0xFFECE7FF),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Text(
          'N',
          style: TextStyle(
            fontSize: _Type.caption,
            fontWeight: FontWeight.w800,
            color: purple,
          ),
        ),
      );
    }

    return Container(
      width: 25,
      height: 25,
      decoration: BoxDecoration(
        color: const Color(0xFFF0ECFF),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(
        code == 'BANKNIFTY'
            ? Icons.account_balance_outlined
            : Icons.bar_chart_rounded,
        color: purple,
        size: 16,
      ),
    );
  }

  Widget _masterInstrumentCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F5FF),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFFEAE3FF),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.track_changes_rounded,
              color: purple,
              size: 21,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Master one instrument.',
                  style: TextStyle(
                    fontSize: _Type.caption,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Focus deeply. Execute better.',
                  style: TextStyle(fontSize: _Type.caption, color: ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _gradientButton({required String text, required VoidCallback? onTap}) {
    final enabled = onTap != null;

    return Container(
      width: double.infinity,
      height: 46,
      decoration: BoxDecoration(
        gradient: enabled
            ? primaryGradient
            : const LinearGradient(colors: [disabled, disabled]),
        borderRadius: BorderRadius.circular(10),
      ),
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white.withOpacity(0.85),
          shadowColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: _Type.buttonLabel,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  static String _formatIndianNumber(int number) {
    final negative = number < 0;
    final digits = number.abs().toString();

    if (digits.length <= 3) {
      return negative ? '-$digits' : digits;
    }

    final lastThree = digits.substring(digits.length - 3);
    var other = digits.substring(0, digits.length - 3);
    final groups = <String>[];

    while (other.length > 2) {
      groups.insert(0, other.substring(other.length - 2));
      other = other.substring(0, other.length - 2);
    }
    if (other.isNotEmpty) {
      groups.insert(0, other);
    }
    groups.add(lastThree);

    final formatted = groups.join(',');
    return negative ? '-$formatted' : formatted;
  }

  static String _numberToWordsIndian(int numberIn) {
    var number = numberIn.abs();
    if (number == 0) return 'Zero';

    const ones = [
      '',
      'One',
      'Two',
      'Three',
      'Four',
      'Five',
      'Six',
      'Seven',
      'Eight',
      'Nine',
      'Ten',
      'Eleven',
      'Twelve',
      'Thirteen',
      'Fourteen',
      'Fifteen',
      'Sixteen',
      'Seventeen',
      'Eighteen',
      'Nineteen',
    ];
    const tens = [
      '',
      '',
      'Twenty',
      'Thirty',
      'Forty',
      'Fifty',
      'Sixty',
      'Seventy',
      'Eighty',
      'Ninety',
    ];

    String twoDigits(int n) {
      if (n < 20) return ones[n];
      final t = tens[n ~/ 10];
      final o = n % 10;
      return o != 0 ? '$t ${ones[o]}' : t;
    }

    String threeDigits(int n) {
      final h = n ~/ 100;
      final rest = n % 100;
      final parts = <String>[];
      if (h != 0) parts.add('${ones[h]} Hundred');
      if (rest != 0) parts.add(twoDigits(rest));
      return parts.join(' ');
    }

    final crore = number ~/ 10000000;
    number %= 10000000;
    final lakh = number ~/ 100000;
    number %= 100000;
    final thousand = number ~/ 1000;
    number %= 1000;
    final hundred = number;

    final parts = <String>[];
    if (crore != 0) parts.add('${twoDigits(crore)} Crore');
    if (lakh != 0) parts.add('${twoDigits(lakh)} Lakh');
    if (thousand != 0) parts.add('${twoDigits(thousand)} Thousand');
    if (hundred != 0) parts.add(threeDigits(hundred));

    return parts.join(' ');
  }
}

// ================================================================
// INDIAN CURRENCY INPUT FORMATTER
// ================================================================

class _IndianCurrencyInputFormatter extends TextInputFormatter {
  _IndianCurrencyInputFormatter({required this.max});

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    digits = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');

    var value = digits.isEmpty ? 0 : int.tryParse(digits) ?? 0;
    if (value > max) value = max;

    final formatted = value == 0
        ? ''
        : _TradingProcessScreenState._formatIndianNumber(value);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

// ================================================================
// ENUM
// ================================================================


class _DottedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double radius;
  final double dashLength;
  final double gapLength;

  const _DottedBorderPainter({
    required this.color,
    this.strokeWidth = 1.2,
    this.radius = 10.0,
    this.dashLength = 4.0,
    this.gapLength = 3.5,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        strokeWidth / 2,
        strokeWidth / 2,
        size.width - strokeWidth,
        size.height - strokeWidth,
      ),
      Radius.circular(radius),
    );

    final path = Path()..addRRect(rrect);
    final dashPath = Path();

    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final length = math.min(dashLength, metric.length - distance);
        dashPath.addPath(
          metric.extractPath(distance, distance + length),
          Offset.zero,
        );
        distance += dashLength + gapLength;
      }
    }
    canvas.drawPath(dashPath, paint);
  }

  @override
  bool shouldRepaint(covariant _DottedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.radius != radius ||
      oldDelegate.dashLength != dashLength ||
      oldDelegate.gapLength != gapLength;
}
