class TradingProcessResponse {
  final String status;
  final String? message;
  final TradingProcessData? payload;

  TradingProcessResponse({required this.status, this.message, this.payload});

  factory TradingProcessResponse.fromJson(Map<String, dynamic> json) {
    return TradingProcessResponse(
      status: json['status']?.toString() ?? '',
      message: json['message']?.toString(),
      payload:
          json['payload'] != null && json['payload'] is Map<String, dynamic>
          ? TradingProcessData.fromJson(json['payload'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'status': status,
    if (message != null) 'message': message,
    if (payload != null) 'payload': payload?.toJson(),
  };
}

/// One analyst linked to a trading process, as returned in the process
/// payload's `analyst_subscriptions` array. Numeric fields arrive as
/// strings, so they are parsed here.
class ProcessAnalyst {
  const ProcessAnalyst({
    required this.subscriptionId,
    required this.analystId,
    required this.analystName,
    this.analystPackageId,
    this.packageName,
    this.profileImage,
    this.subscriptionStatus = '',
  });

  factory ProcessAnalyst.fromJson(Map<String, dynamic> json) {
    return ProcessAnalyst(
      subscriptionId:
          int.tryParse(json['analyst_subscription_id']?.toString() ?? '') ?? 0,
      analystId: int.tryParse(json['analyst_id']?.toString() ?? '') ?? 0,
      analystName: json['analyst_name']?.toString() ?? '',
      analystPackageId: int.tryParse(
        json['analyst_package_id']?.toString() ?? '',
      ),
      packageName: json['package_name']?.toString(),
      profileImage: json['profile_image']?.toString(),
      subscriptionStatus: json['subscription_status']?.toString() ?? '',
    );
  }

  static List<ProcessAnalyst> listFrom(Object? json) {
    if (json is! List) return const [];
    return [
      for (final item in json)
        if (item is Map)
          ProcessAnalyst.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  final int subscriptionId;
  final int analystId;
  final String analystName;
  final int? analystPackageId;
  final String? packageName;

  /// Absolute URL; the API already resolves it for the environment.
  final String? profileImage;

  final String subscriptionStatus;

  bool get isActive => subscriptionStatus == 'active';

  Map<String, dynamic> toJson() => {
    'analyst_subscription_id': subscriptionId,
    'analyst_id': analystId,
    'analyst_name': analystName,
    if (analystPackageId != null) 'analyst_package_id': analystPackageId,
    if (packageName != null) 'package_name': packageName,
    if (profileImage != null) 'profile_image': profileImage,
    'subscription_status': subscriptionStatus,
  };
}

class TradingProcessData {
  final String id;
  final String userId;
  final String tradingSegment;
  final String instrument;

  /// `option_buying` or `option_selling`; null outside the options segment.
  final String? optionTradeType;
  final String tradingCapital;
  final String tradesPerDay;
  final String maxRiskPercent;
  final String maxRiskAmount;
  final String marketEntryTime;
  final String brokingApp;
  final String permissionOverlayEnabled;
  final String permissionUsageStatsEnabled;
  final String termsAccepted;
  final String status;
  final String tradingSetupType;
  final String createdAt;
  final String updatedAt;
  final int isMindControllActive;

  /// First selected analyst, kept by the API for backward compatibility.
  final int? analystId;
  final int? analystPackageId;
  final int? analystSubscriptionId;

  /// Every analyst linked to the process — one or two. This is the source
  /// of truth for analyst UI; the singular fields above mirror its first row.
  final List<ProcessAnalyst> analystSubscriptions;

  /// Whether the process is driven by one or two subscribed analysts.
  ///
  /// Read from the linked subscriptions, never from [tradingSetupType]: that
  /// field now only ever holds `zeno_ai_signals` or `own_setup`, and the
  /// retired `analyst_subscription` value was migrated to `zeno_ai_signals`
  /// server side. [analystSubscriptions] is the source of truth;
  /// [analystSubscriptionId] is its legacy single-analyst mirror.
  bool get followsAnalyst =>
      analystSubscriptions.isNotEmpty || analystSubscriptionId != null;

  TradingProcessData({
    required this.id,
    required this.userId,
    required this.tradingSegment,
    required this.instrument,
    this.optionTradeType,
    required this.tradingCapital,
    required this.tradesPerDay,
    required this.maxRiskPercent,
    required this.maxRiskAmount,
    required this.marketEntryTime,
    required this.brokingApp,
    required this.permissionOverlayEnabled,
    required this.permissionUsageStatsEnabled,
    required this.termsAccepted,
    required this.status,
    required this.tradingSetupType,
    required this.createdAt,
    required this.updatedAt,
    required this.isMindControllActive,
    this.analystId,
    this.analystPackageId,
    this.analystSubscriptionId,
    this.analystSubscriptions = const [],
  });

  factory TradingProcessData.fromJson(Map<String, dynamic> json) {
    return TradingProcessData(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      tradingSegment: json['trading_segment']?.toString() ?? '',
      instrument: json['instrument']?.toString() ?? '',
      optionTradeType: json['option_trade_type']?.toString(),
      tradingCapital: json['trading_capital']?.toString() ?? '0',
      tradesPerDay: json['trades_per_day']?.toString() ?? '1',
      maxRiskPercent: json['max_risk_percent']?.toString() ?? '0',
      maxRiskAmount: json['max_risk_amount']?.toString() ?? '0',
      marketEntryTime: json['market_entry_time']?.toString() ?? '',
      brokingApp: json['broking_app']?.toString() ?? '',
      permissionOverlayEnabled:
          json['permission_overlay_enabled']?.toString() ?? '0',
      permissionUsageStatsEnabled:
          json['permission_usage_stats_enabled']?.toString() ?? '0',
      termsAccepted: json['terms_accepted']?.toString() ?? '0',
      status: json['status']?.toString() ?? '',
      tradingSetupType:
          json['trading_setup_type']?.toString() ?? 'zeno_ai_signals',
      createdAt: json['created_at']?.toString() ?? '',
      updatedAt: json['updated_at']?.toString() ?? '',
      isMindControllActive: json['is_mind_controll_active'] != null
          ? int.tryParse(json['is_mind_controll_active'].toString()) ?? 0
          : 0,
      analystId: int.tryParse(json['analyst_id']?.toString() ?? ''),
      analystPackageId: int.tryParse(
        json['analyst_package_id']?.toString() ?? '',
      ),
      analystSubscriptionId: int.tryParse(
        json['analyst_subscription_id']?.toString() ?? '',
      ),
      analystSubscriptions: ProcessAnalyst.listFrom(
        json['analyst_subscriptions'],
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'trading_segment': tradingSegment,
    'instrument': instrument,
    if (optionTradeType != null) 'option_trade_type': optionTradeType,
    'trading_capital': tradingCapital,
    'trades_per_day': tradesPerDay,
    'max_risk_percent': maxRiskPercent,
    'max_risk_amount': maxRiskAmount,
    'market_entry_time': marketEntryTime,
    'broking_app': brokingApp,
    'permission_overlay_enabled': permissionOverlayEnabled,
    'permission_usage_stats_enabled': permissionUsageStatsEnabled,
    'terms_accepted': termsAccepted,
    'status': status,
    'trading_setup_type': tradingSetupType,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'is_mind_controll_active': isMindControllActive,
    if (analystId != null) 'analyst_id': analystId,
    if (analystPackageId != null) 'analyst_package_id': analystPackageId,
    if (analystSubscriptionId != null)
      'analyst_subscription_id': analystSubscriptionId,
    if (analystSubscriptions.isNotEmpty)
      'analyst_subscriptions': [
        for (final item in analystSubscriptions) item.toJson(),
      ],
  };

  TradingProcessData copyWith({
    String? id,
    String? userId,
    String? tradingSegment,
    String? instrument,
    String? optionTradeType,
    String? tradingCapital,
    String? tradesPerDay,
    String? maxRiskPercent,
    String? maxRiskAmount,
    String? marketEntryTime,
    String? brokingApp,
    String? permissionOverlayEnabled,
    String? permissionUsageStatsEnabled,
    String? termsAccepted,
    String? status,
    String? tradingSetupType,
    String? createdAt,
    String? updatedAt,
    int? isMindControllActive,
    int? analystId,
    int? analystPackageId,
    int? analystSubscriptionId,
    List<ProcessAnalyst>? analystSubscriptions,
  }) {
    return TradingProcessData(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      tradingSegment: tradingSegment ?? this.tradingSegment,
      instrument: instrument ?? this.instrument,
      optionTradeType: optionTradeType ?? this.optionTradeType,
      tradingCapital: tradingCapital ?? this.tradingCapital,
      tradesPerDay: tradesPerDay ?? this.tradesPerDay,
      maxRiskPercent: maxRiskPercent ?? this.maxRiskPercent,
      maxRiskAmount: maxRiskAmount ?? this.maxRiskAmount,
      marketEntryTime: marketEntryTime ?? this.marketEntryTime,
      brokingApp: brokingApp ?? this.brokingApp,
      permissionOverlayEnabled:
          permissionOverlayEnabled ?? this.permissionOverlayEnabled,
      permissionUsageStatsEnabled:
          permissionUsageStatsEnabled ?? this.permissionUsageStatsEnabled,
      termsAccepted: termsAccepted ?? this.termsAccepted,
      status: status ?? this.status,
      tradingSetupType: tradingSetupType ?? this.tradingSetupType,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isMindControllActive: isMindControllActive ?? this.isMindControllActive,
      analystId: analystId ?? this.analystId,
      analystPackageId: analystPackageId ?? this.analystPackageId,
      analystSubscriptionId:
          analystSubscriptionId ?? this.analystSubscriptionId,
      analystSubscriptions: analystSubscriptions ?? this.analystSubscriptions,
    );
  }
}
