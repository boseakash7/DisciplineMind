import 'package:discipline_mind/common/app_colors.dart';
import 'package:discipline_mind/common/common.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/analyst_subscriptions_screen.dart';
import 'package:discipline_mind/ui/widgets/app_motion.dart';
import 'package:discipline_mind/controller/trading_process_controller.dart';
import 'package:discipline_mind/model/process_instrument_model.dart';
import 'package:discipline_mind/services/analyst_service.dart';
import 'package:discipline_mind/services/process_instrument_service.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/add_analyst_subscription_screen.dart';
import 'package:discipline_mind/ui/main_home/analyst_subscription/widgets/analyst_state_views.dart';
import 'package:discipline_mind/model/trading_process_model.dart';
import 'package:discipline_mind/ui/widgets/app_toast.dart';
import 'package:discipline_mind/services/trading_apps_service.dart';
import 'package:discipline_mind/ui/widgets/broker_catalog.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ProcessDetailScreen extends StatefulWidget {
  const ProcessDetailScreen({super.key});

  @override
  State<ProcessDetailScreen> createState() => _ProcessDetailScreenState();
}

class _ProcessDetailScreenState extends State<ProcessDetailScreen> {
  final TradingProcessController _controller = Get.put(
    TradingProcessController(),
  );

  @override
  void initState() {
    super.initState();
    _controller.fetchProcess();
  }

  /// Analysts are managed on the subscriptions screen; the process is
  /// refreshed afterwards so the linked list stays in step.
  Future<void> _openAnalystSubscriptions(BuildContext context) async {
    final userId = Common.userData.value?.payload?.id?.toString();
    if (userId == null || userId.isEmpty) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AnalystSubscriptionsScreen(
          userId: userId,
          userName: Common.userData.value?.payload?.fullName,
        ),
      ),
    );
    await _controller.fetchProcess();
  }

  static String _setupTypeLabel(TradingProcessData process) {
    if (process.followsAnalyst) return 'ANALYST';
    return process.tradingSetupType == 'zeno_ai_signals'
        ? 'ZENO AI'
        : 'OWN SETUP';
  }

  String _formatCurrency(String raw) {
    if (raw.trim().isEmpty) return '₹ 0.00';
    final clean = raw.trim().replaceAll(',', '');
    final numVal = double.tryParse(clean);
    if (numVal == null) return '₹ $raw';
    final parts = numVal.toStringAsFixed(numVal % 1 == 0 ? 0 : 2).split('.');
    final intPart = parts[0];
    String result = '';
    final len = intPart.length;
    if (len <= 3) {
      result = intPart;
    } else {
      final last3 = intPart.substring(len - 3);
      final rest = intPart.substring(0, len - 3);
      final buffer = StringBuffer();
      for (int i = 0; i < rest.length; i++) {
        if (i > 0 && (rest.length - i) % 2 == 0) {
          buffer.write(',');
        }
        buffer.write(rest[i]);
      }
      result = '${buffer.toString()},$last3';
    }
    if (parts.length > 1) {
      result = '$result.${parts[1]}';
    }
    return '₹ $result';
  }

  /// Display name for a stored `broking_app` key, via the shared catalogue so
  /// all 20 brokers render properly rather than only the original three.
  static String _formatBrokerName(String raw) {
    if (raw.trim().isEmpty) return '--';
    final match = brokerForBrokingAppKey(raw);
    if (match != null) return match.name;
    final trimmed = raw.trim();
    return trimmed[0].toUpperCase() + trimmed.substring(1);
  }

  String _formatTime(String raw) {
    if (raw.trim().isEmpty) return '--';
    final trimmed = raw.trim();
    try {
      if (trimmed.contains(':')) {
        final parts = trimmed.split(':');
        final hour = int.parse(parts[0]);
        final min = int.parse(parts[1]);
        final isPm = hour >= 12;
        final h12 = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
        final minStr = min.toString().padLeft(2, '0');
        final amPm = isPm ? 'PM' : 'AM';
        return '$h12:$minStr $amPm';
      }
    } catch (_) {}
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryTextColor = isDark ? Colors.white : const Color(0xFF10122D);
    final secondaryTextColor = isDark
        ? Colors.white60
        : const Color(0xFF70717F);
    final cardBg = isDark ? const Color(0xFF1E222A) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF2C3240)
        : const Color(0xFFE2E0E9);

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF121418)
          : const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: BackButton(color: primaryTextColor),
        title: Text(
          'Trading Process',
          style: TextStyle(
            color: primaryTextColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: AppColors.primary),
            onPressed: () => _controller.fetchProcess(),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Obx(() {
        if (_controller.isLoading.value) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }

        final process = _controller.currentProcess.value;

        if (process == null) {
          return RefreshIndicator(
            onRefresh: () => _controller.fetchProcess(),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 60),
                Icon(
                  Icons.alt_route_rounded,
                  size: 64,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    _controller.errorMessage.value.isNotEmpty
                        ? _controller.errorMessage.value
                        : 'No trading process configured yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: secondaryTextColor,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Center(
                  child: OutlinedButton.icon(
                    onPressed: () => _controller.fetchProcess(),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Try Again'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () => _controller.fetchProcess(),
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Status Header Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(isDark ? 0.2 : 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'Process #${process.id}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF208052,
                                  ).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF208052),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      process.status.toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF208052),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '${process.tradingSegment.toUpperCase()} • ${_setupTypeLabel(process)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: secondaryTextColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _instrumentLabel(process),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: primaryTextColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Market Entry at ${_formatTime(process.marketEntryTime)} • Broker: ${process.brokingApp.toUpperCase()}',
                        style: TextStyle(
                          fontSize: 13,
                          color: secondaryTextColor,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Edit Button
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: () => _openEditProcessSheet(context, process),
                    icon: const Icon(Icons.edit_note_rounded, size: 22),
                    label: const Text(
                      'EDIT PROCESS PARAMETERS',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(
                        color: Color(0xFF2B4BF2),
                        width: 1.8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),

                if (process.followsAnalyst) ...[
                  const SizedBox(height: 20),
                  Text(
                    'Your Analysts',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: primaryTextColor,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _AnalystSummaryRow(
                    analysts: process.analystSubscriptions,
                    fieldBg: cardBg,
                    borderColor: borderColor,
                    primaryTextColor: primaryTextColor,
                    secondaryTextColor: secondaryTextColor,
                    onManage: () => _openAnalystSubscriptions(context),
                  ),
                ],

                const SizedBox(height: 20),

                // Parameters Grid
                Text(
                  'Risk & Capital Parameters',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: primaryTextColor,
                  ),
                ),
                const SizedBox(height: 12),

                _buildParamTile(
                  title: 'Trading Capital',
                  value: _formatCurrency(process.tradingCapital),
                  icon: Icons.account_balance_wallet_outlined,
                  cardBg: cardBg,
                  borderColor: borderColor,
                  primaryTextColor: primaryTextColor,
                  secondaryTextColor: secondaryTextColor,
                ),
                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: _buildParamTile(
                        title: 'Max Risk %',
                        value: '${process.maxRiskPercent}%',
                        icon: Icons.percent_rounded,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        primaryTextColor: primaryTextColor,
                        secondaryTextColor: secondaryTextColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildParamTile(
                        title: 'Max Risk Amount',
                        value: _formatCurrency(process.maxRiskAmount),
                        icon: Icons.security_rounded,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        primaryTextColor: const Color(0xFFCC3B4D),
                        secondaryTextColor: secondaryTextColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: _buildParamTile(
                        title: 'Trades / Day',
                        value: '${process.tradesPerDay} Trades',
                        icon: Icons.repeat_rounded,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        primaryTextColor: primaryTextColor,
                        secondaryTextColor: secondaryTextColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildParamTile(
                        title: 'Entry Time',
                        value: _formatTime(process.marketEntryTime),
                        icon: Icons.access_time_rounded,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        primaryTextColor: primaryTextColor,
                        secondaryTextColor: secondaryTextColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: _buildParamTile(
                        title: 'Trading Segment',
                        value: process.tradingSegment.toUpperCase(),
                        icon: Icons.candlestick_chart_rounded,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        primaryTextColor: primaryTextColor,
                        secondaryTextColor: secondaryTextColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildParamTile(
                        title: 'Broking App',
                        value: _formatBrokerName(process.brokingApp),
                        icon: Icons.storefront_rounded,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        primaryTextColor: const Color(0xFF2B4BF2),
                        secondaryTextColor: secondaryTextColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Security & Permissions
                Text(
                  'Mind Control Guard Protections',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: primaryTextColor,
                  ),
                ),
                const SizedBox(height: 12),

                _buildProtectionTile(
                  title: 'System Overlay Protection',
                  subtitle: 'Prevents emotional overtrading & impulsive trades',
                  enabled: process.permissionOverlayEnabled == '1',
                  cardBg: cardBg,
                  borderColor: borderColor,
                  primaryTextColor: primaryTextColor,
                  secondaryTextColor: secondaryTextColor,
                ),
                const SizedBox(height: 10),

                _buildProtectionTile(
                  title: 'Usage Stats Guard',
                  subtitle:
                      'Monitors disciplined adherence during market hours',
                  enabled: process.permissionUsageStatsEnabled == '1',
                  cardBg: cardBg,
                  borderColor: borderColor,
                  primaryTextColor: primaryTextColor,
                  secondaryTextColor: secondaryTextColor,
                ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildParamTile({
    required String title,
    required String value,
    required IconData icon,
    required Color cardBg,
    required Color borderColor,
    required Color primaryTextColor,
    required Color secondaryTextColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    color: secondaryTextColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: primaryTextColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProtectionTile({
    required String title,
    required String subtitle,
    required bool enabled,
    required Color cardBg,
    required Color borderColor,
    required Color primaryTextColor,
    required Color secondaryTextColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(
            enabled
                ? Icons.check_circle_rounded
                : Icons.remove_circle_outline_rounded,
            color: enabled ? const Color(0xFF208052) : Colors.grey,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: primaryTextColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: secondaryTextColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Whether an options user buys or sells. Equity and futures have no second
  /// choice, but one saved by an older app may still hold an instrument.
  String _instrumentLabel(TradingProcessData process) {
    final label =
        OptionTradeType.labelOf(process.optionTradeType) ??
        process.instrument.trim();
    return label.isEmpty
        ? process.tradingSegment.trim().capitalizeFirst ?? ''
        : label;
  }

  void _openEditProcessSheet(BuildContext context, TradingProcessData process) {
    showAppModalSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) =>
          _EditProcessModal(process: process, controller: _controller),
    );
  }
}

class _EditProcessModal extends StatefulWidget {
  final TradingProcessData process;
  final TradingProcessController controller;

  const _EditProcessModal({required this.process, required this.controller});

  @override
  State<_EditProcessModal> createState() => _EditProcessModalState();
}

class _EditProcessModalState extends State<_EditProcessModal> {
  late final TextEditingController _capitalController;
  late String _segment;
  late String _setupType;

  /// Options only; null until one is picked.
  String? _optionTradeType;

  List<OptionTradeType>? _optionTypes;
  String? _optionTypesError;

  /// Own setup in equity or futures only; null until one is picked.
  String? _instrument;
  List<ProcessInstrument>? _instruments;
  String? _instrumentsError;

  /// Analysts the process will be linked to once saved.
  late List<ProcessAnalyst> _analysts = widget.process.analystSubscriptions;
  bool _loadingAnalysts = false;
  String? _analystsError;

  /// Drops the answer to a lookup whose selection has since changed.
  int _analystsRequest = 0;
  late String _tradesPerDay;
  late String _entryTime;
  late String _brokingApp;

  final List<String> _setupTypes = ['Zeno AI Signals', 'Own Setup'];
  final List<String> _tradesOptions = ['1', '2'];

  /// Bundled brokers plus anything the trading-apps API added.
  List<BrokerItem> _brokerList() {
    final apiApps = Get.isRegistered<TradingAppsService>()
        ? Get.find<TradingAppsService>().apps.map(
            (a) => (name: a.name, packageName: a.packageName),
          )
        : const <({String name, String packageName})>[];
    return effectiveBrokerList(apiApps);
  }

  @override
  void initState() {
    super.initState();
    final p = widget.process;
    final capClean = p.tradingCapital.replaceAll('.00', '').replaceAll(',', '');
    _capitalController = TextEditingController(text: capClean);

    // Segment matching
    final pSeg = p.tradingSegment.toLowerCase();
    _segment = pSeg.contains('equity')
        ? 'Equity'
        : pSeg.contains('option')
        ? 'Options'
        : 'Futures';

    // Setup Type matching
    final pSetup = p.tradingSetupType.toLowerCase();
    _setupType = pSetup.contains('own') ? 'Own Setup' : 'Zeno AI Signals';

    if (_isOptions) {
      _optionTradeType =
          p.optionTradeType ?? OptionTradeType.codeFrom(p.instrument);
      _loadOptionTypes();
    } else {
      final saved = p.instrument.trim();
      _instrument = saved.isEmpty ? null : saved;
      if (_needsInstrument) _loadInstruments();
    }

    // Trades per day: 1 or 2
    _tradesPerDay = (p.tradesPerDay == '1') ? '1' : '2';

    // Entry time
    _entryTime = p.marketEntryTime.isNotEmpty ? p.marketEntryTime : '09:15:00';

    // Broking App
    // Resolve against the shared catalogue so all 20 brokers round-trip.
    _brokingApp =
        brokerForBrokingAppKey(p.brokingApp)?.name ?? p.brokingApp.trim();
  }

  bool get _isOptions => _segment == 'Options';

  /// Own setup signals are for one index; analysts choose their own.
  bool get _needsInstrument => !_isOptions && _setupType == 'Own Setup';

  Future<void> _loadInstruments() async {
    final result = await const ProcessInstrumentService().fetchInstruments(
      _segment,
    );
    if (!mounted) return;
    setState(() {
      _instruments = result.data;
      _instrumentsError = result.ok ? null : result.message;
    });
  }

  bool _isSelected(ProcessInstrument item) =>
      item.code == ProcessInstrument.codeOf(_instrument ?? '');

  void _chooseSetup(String setup) {
    setState(() => _setupType = setup);
    if (_needsInstrument && _instruments == null) _loadInstruments();
  }

  Future<void> _loadOptionTypes() async {
    final result = await const ProcessInstrumentService()
        .fetchOptionTradeTypes();
    if (!mounted) return;
    setState(() {
      _optionTypes = result.data;
      _optionTypesError = result.ok ? null : result.message;
    });
  }

  /// The choices in the sheet, saved or not.
  AnalystSelection get _selection => AnalystSelection(
    segment: _segment.toLowerCase(),
    optionTradeType: _optionTradeType,
  );

  /// Whether the linked analysts may no longer cover the choices.
  bool get _selectionChanged =>
      AnalystSelection.fromProcess(widget.process)?.optionTradeType !=
      _optionTradeType;

  void _choose(String optionTradeType) {
    setState(() => _optionTradeType = optionTradeType);
    _refreshAnalysts();
  }

  /// Works out which analysts fit the choices: the linked ones while those
  /// are as saved, else the user's subscriptions that cover the new ones.
  /// [includeSubscribed] also adds the ones just subscribed to.
  Future<void> _refreshAnalysts({bool includeSubscribed = false}) async {
    final request = ++_analystsRequest;
    final linked = _selectionChanged
        ? const <ProcessAnalyst>[]
        : widget.process.analystSubscriptions;
    if (!_selectionChanged && !includeSubscribed) {
      setState(() {
        _analysts = linked;
        _analystsError = null;
        _loadingAnalysts = false;
      });
      return;
    }

    setState(() {
      _analysts = linked;
      _analystsError = null;
      _loadingAnalysts = true;
    });
    final service = AnalystService();
    final (available, subscriptions) = await (
      service.fetchAnalysts(selection: _selection),
      service.fetchSubscriptions(int.tryParse(widget.process.userId) ?? 0),
    ).wait;
    if (!mounted || request != _analystsRequest) return;

    setState(() {
      _loadingAnalysts = false;
      if (!available.ok || !subscriptions.ok) {
        _analystsError = available.ok
            ? subscriptions.message
            : available.message;
        return;
      }
      final names = {for (final item in available.data!) item.id: item.name};
      _analysts = [
        ...linked,
        for (final item in subscriptions.data!)
          if (item.isActive &&
              !item.mitcPending &&
              names.containsKey(item.analystId) &&
              !linked.any((saved) => saved.subscriptionId == item.id))
            ProcessAnalyst(
              subscriptionId: item.id,
              analystId: item.analystId,
              analystName: names[item.analystId]!,
              subscriptionStatus: item.status,
            ),
      ].take(2).toList();
    });
  }

  String? get _missingChoice => _isOptions && _optionTradeType == null
      ? 'Please choose how to trade options'
      : null;

  @override
  void dispose() {
    _capitalController.dispose();
    super.dispose();
  }

  bool get _followsAnalyst => widget.process.followsAnalyst;

  int get _tradingCapital =>
      int.tryParse(_capitalController.text.trim().replaceAll(',', '')) ?? 0;

  /// Opens Featured and Search for the analysts available for the choices in
  /// the sheet, where the user can subscribe to one.
  Future<void> _findAnalysts() async {
    final missing = _missingChoice;
    if (missing != null) {
      AppToast.showToast(missing);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => AddAnalystSubscriptionScreen(
          userId: widget.process.userId,
          selection: _selection,
        ),
      ),
    );
    if (mounted) await _refreshAnalysts(includeSubscribed: true);
  }

  int get _maxRiskAmount => (_tradingCapital * 0.02).round();

  String _formatTimeDisplay(String raw) {
    try {
      if (raw.contains(':')) {
        final parts = raw.split(':');
        final h = int.parse(parts[0]);
        final m = int.parse(parts[1]);
        final isPm = h >= 12;
        final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
        final mStr = m.toString().padLeft(2, '0');
        return '$h12:$mStr ${isPm ? 'PM' : 'AM'}';
      }
    } catch (_) {}
    return raw;
  }

  Future<void> _pickEntryTime() async {
    TimeOfDay initial = const TimeOfDay(hour: 9, minute: 15);
    try {
      if (_entryTime.contains(':')) {
        final parts = _entryTime.split(':');
        initial = TimeOfDay(
          hour: int.parse(parts[0]),
          minute: int.parse(parts[1]),
        );
      }
    } catch (_) {}

    final picked = await showTimePicker(context: context, initialTime: initial);

    if (picked != null) {
      final hourStr = picked.hour.toString().padLeft(2, '0');
      final minStr = picked.minute.toString().padLeft(2, '0');
      setState(() {
        _entryTime = '$hourStr:$minStr:00';
      });
    }
  }

  Future<void> _submit() async {
    final cap = _tradingCapital;
    if (cap < 1000) {
      AppToast.showToast('Minimum capital is ₹1,000');
      return;
    }

    final missing = _missingChoice;
    if (missing != null) {
      AppToast.showToast(missing);
      return;
    }
    if (_needsInstrument && _instrument == null) {
      AppToast.showToast('Please select an index');
      return;
    }
    if (_loadingAnalysts) {
      AppToast.showToast('Please wait while your analysts are checked');
      return;
    }
    if (_analystsError != null) {
      AppToast.showToast(_analystsError!);
      return;
    }
    if (_followsAnalyst && _selectionChanged && _analysts.isEmpty) {
      AppToast.showToast('Please choose an analyst for this selection');
      return;
    }

    final apiBroker = brokingAppKeyForName(_brokingApp);

    // The list always replaces the process's analysts, so one that does not
    // cover a changed selection is unlinked by leaving it out.
    final analystIds = [
      for (final analyst in _analysts) analyst.subscriptionId,
    ];
    final setupType = _setupType == 'Own Setup'
        ? 'own_setup'
        : 'zeno_ai_signals';

    final success = await widget.controller.editProcess(
      processId: widget.process.id,
      userId: widget.process.userId,
      tradingSegment: _segment.toLowerCase(),
      // Sent only when it changes: the backend refuses the field during
      // market hours even when it holds the saved value.
      tradingSetupType:
          _followsAnalyst || setupType == widget.process.tradingSetupType
          ? null
          : setupType,
      analystSubscriptionIds: analystIds,
      instrument: _needsInstrument ? _instrument : null,
      optionTradeType: _optionTradeType,
      tradingCapital: cap.toString(),
      tradesPerDay: _tradesPerDay,
      maxRiskPercent: '2',
      marketEntryTime: _entryTime,
      brokingApp: apiBroker,
      permissionOverlayEnabled: widget.process.permissionOverlayEnabled,
      permissionUsageStatsEnabled: widget.process.permissionUsageStatsEnabled,
      termsAccepted: '1',
    );

    if (success && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E222A) : Colors.white;
    final primaryTextColor = isDark ? Colors.white : const Color(0xFF10122D);
    final secondaryTextColor = isDark
        ? Colors.white60
        : const Color(0xFF70717F);
    final fieldBg = isDark ? const Color(0xFF14171D) : const Color(0xFFF7F8FA);
    final borderColor = isDark
        ? const Color(0xFF2C3240)
        : const Color(0xFFE2E0E9);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.only(
          top: 20,
          left: 20,
          right: 20,
          bottom:
              MediaQuery.of(context).viewInsets.bottom +
              MediaQuery.of(context).padding.bottom +
              20,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Edit Trading Process',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: primaryTextColor,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 1. Trading Segment
              _buildLabel('Trading Segment', secondaryTextColor),
              const SizedBox(height: 8),
              // Locked: the analyst subscriptions were taken for this segment.
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: fieldBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor, width: 1.2),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _segment,
                        style: TextStyle(
                          color: primaryTextColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 17,
                      color: secondaryTextColor,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "The segment can't be changed once the process is created.",
                style: TextStyle(fontSize: 11.5, color: secondaryTextColor),
              ),
              const SizedBox(height: 16),

              // 1.5. Trading Setup Type. Not offered once an analyst is
              // linked, as before.
              if (!_followsAnalyst) ...[
                _buildLabel('Trading Setup', secondaryTextColor),
                const SizedBox(height: 8),
                Row(
                  children: _setupTypes.map((setup) {
                    final selected = _setupType == setup;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: setup == _setupTypes.first ? 8 : 0,
                          left: setup == _setupTypes.last ? 8 : 0,
                        ),
                        child: InkWell(
                          onTap: () => _chooseSetup(setup),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected ? AppColors.primary : fieldBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selected
                                    ? AppColors.primary
                                    : borderColor,
                                width: 1.2,
                              ),
                            ),
                            child: Text(
                              setup,
                              style: TextStyle(
                                color: selected
                                    ? Colors.white
                                    : primaryTextColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
              ],

              // 2. Buying or selling, for options only
              if (_isOptions) ...[
                if (_optionTypes != null) ...[
                  _buildLabel('Options Trading', secondaryTextColor),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final type in _optionTypes!)
                        Expanded(
                          child: _choiceButton(
                            label: type.name,
                            selected: _optionTradeType == type.code,
                            onTap: () => _choose(type.code),
                            textColor: primaryTextColor,
                            fieldBg: fieldBg,
                            borderColor: borderColor,
                          ),
                        ),
                    ],
                  ),
                ] else if (_optionTypesError == null)
                  const AnalystLoadingView(message: 'Loading choices…')
                else
                  AnalystErrorView(
                    message: _optionTypesError!,
                    onRetry: () {
                      setState(() => _optionTypesError = null);
                      _loadOptionTypes();
                    },
                  ),
                const SizedBox(height: 16),
              ],

              // The index the own setup signals are for
              if (_needsInstrument) ...[
                _buildLabel('Select Index', secondaryTextColor),
                const SizedBox(height: 8),
                if (_instruments != null)
                  // Rows of three, so a longer list from the API still fits.
                  for (var row = 0; row < _instruments!.length; row += 3)
                    Padding(
                      padding: EdgeInsets.only(top: row == 0 ? 0 : 8),
                      child: Row(
                        children: [
                          for (var i = row; i < row + 3; i++)
                            Expanded(
                              child: i < _instruments!.length
                                  ? _choiceButton(
                                      label: _instruments![i].name,
                                      selected: _isSelected(_instruments![i]),
                                      onTap: () => setState(
                                        () =>
                                            _instrument = _instruments![i].name,
                                      ),
                                      textColor: primaryTextColor,
                                      fieldBg: fieldBg,
                                      borderColor: borderColor,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    )
                else if (_instrumentsError == null)
                  const AnalystLoadingView(message: 'Loading indices…')
                else
                  AnalystErrorView(
                    message: _instrumentsError!,
                    onRetry: () {
                      setState(() => _instrumentsError = null);
                      _loadInstruments();
                    },
                  ),
                const SizedBox(height: 16),
              ],

              // 2.5. Analysts available for the choices above
              _buildLabel('Your Analysts', secondaryTextColor),
              const SizedBox(height: 8),
              if (_loadingAnalysts)
                const AnalystLoadingView(message: 'Checking your analysts…')
              else if (_analystsError != null)
                AnalystErrorView(
                  message: _analystsError!,
                  onRetry: () => _refreshAnalysts(includeSubscribed: true),
                )
              else
                _AnalystSummaryRow(
                  analysts: _analysts,
                  fieldBg: fieldBg,
                  borderColor: borderColor,
                  primaryTextColor: primaryTextColor,
                  secondaryTextColor: secondaryTextColor,
                  onManage: _findAnalysts,
                  actionLabel: 'Find analysts',
                ),
              const SizedBox(height: 16),

              // 3. Trading Capital (₹)
              _buildLabel('Trading Capital (₹)', secondaryTextColor),
              const SizedBox(height: 8),
              TextField(
                controller: _capitalController,
                keyboardType: TextInputType.number,
                style: TextStyle(
                  color: primaryTextColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'e.g. 500000',
                  filled: true,
                  fillColor: fieldBg,
                  prefixIcon: const Icon(
                    Icons.currency_rupee,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Max Risk Display (Fixed 2% as in Create Process)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF28233D)
                      : const Color(0xFFF7F4FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF3F3760)
                        : const Color(0xFFE2DCF7),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          color: AppColors.primary,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Max Risk per Trade (2%)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: primaryTextColor,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '₹ $_maxRiskAmount',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Trades Per Day (1 or 2)
              _buildLabel('Trades Per Day (Max 2)', secondaryTextColor),
              const SizedBox(height: 8),
              Row(
                children: _tradesOptions.map((t) {
                  final selected = _tradesPerDay == t;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: t == '1' ? 8 : 0,
                        left: t == '2' ? 8 : 0,
                      ),
                      child: InkWell(
                        onTap: () => setState(() => _tradesPerDay = t),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected ? AppColors.primary : fieldBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected ? AppColors.primary : borderColor,
                              width: 1.2,
                            ),
                          ),
                          child: Text(
                            '$t Trade${t == '1' ? '' : 's'} / Day',
                            style: TextStyle(
                              color: selected ? Colors.white : primaryTextColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // 5. Broking App - same picker as process setup.
              _buildLabel('Broking App', secondaryTextColor),
              const SizedBox(height: 8),
              BrokerGrid(
                brokers: _brokerList(),
                selectedPackageName: brokerPackageForName(_brokingApp),
                onSelected: (item) => setState(() => _brokingApp = item.name),
              ),
              const SizedBox(height: 16),

              // 6. Market Entry Time (Default 09:15 AM)
              _buildLabel('Market Entry Time', secondaryTextColor),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickEntryTime,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: fieldBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatTimeDisplay(_entryTime),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: primaryTextColor,
                        ),
                      ),
                      const Icon(
                        Icons.access_time_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Save Button
              Obx(() {
                final updating = widget.controller.isUpdating.value;
                return SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: updating ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: updating
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'SAVE & UPDATE PROCESS',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              letterSpacing: 0.5,
                            ),
                          ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choiceButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required Color textColor,
    required Color fieldBg,
    required Color borderColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : fieldBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppColors.primary : borderColor,
              width: 1.2,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? Colors.white : textColor,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text, Color color) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: 0.2,
      ),
    );
  }
}

/// The analysts linked to an analyst-backed process, with the way to change
/// them. The list comes from the process payload's `analyst_subscriptions`.
class _AnalystSummaryRow extends StatelessWidget {
  const _AnalystSummaryRow({
    required this.analysts,
    required this.fieldBg,
    required this.borderColor,
    required this.primaryTextColor,
    required this.secondaryTextColor,
    required this.onManage,
    this.actionLabel = 'Change',
  });

  final List<ProcessAnalyst> analysts;
  final Color fieldBg;
  final Color borderColor;
  final Color primaryTextColor;
  final Color secondaryTextColor;
  final VoidCallback onManage;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final names = [
      for (final analyst in analysts)
        if (analyst.analystName.isNotEmpty) analyst.analystName,
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: fieldBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Row(
        children: [
          Icon(
            Icons.verified_user_outlined,
            size: 20,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  analysts.isEmpty
                      ? 'No analyst for this selection'
                      : names.isEmpty
                      ? 'Analyst subscription'
                      : names.join(' • '),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: primaryTextColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${analysts.length} of 2 analysts linked to this process',
                  style: TextStyle(fontSize: 11.5, color: secondaryTextColor),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onManage,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 36),
            ),
            child: Text(
              actionLabel,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
