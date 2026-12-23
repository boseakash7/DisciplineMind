import 'package:flutter/foundation.dart';

import '../common/indian_digits.dart';

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

int? _asIntOrNull(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

String _asString(Object? value) => value?.toString().trim() ?? '';

/// Tolerates `true`, `1`, `"1"` and `"true"`. [fallback] covers a backend
/// that omits the field entirely.
bool _asBool(Object? value, {required bool fallback}) {
  if (value == null) return fallback;
  if (value is bool) return value;
  if (value is num) return value != 0;

  final text = value.toString().trim().toLowerCase();
  if (text.isEmpty) return fallback;
  return text == '1' || text == 'true' || text == 'yes';
}

String? _asStringOrNull(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

/// Unix seconds -> local time.
DateTime? _asDate(Object? value) {
  final seconds = _asIntOrNull(value);
  if (seconds == null || seconds == 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
}

const Map<String, String> _currencySymbols = {
  'INR': '₹',
  'USD': '\$',
  'EUR': '€',
  'GBP': '£',
};

/// Formats an amount with the symbol for the currency the API reported,
/// falling back to the raw code for anything unmapped.
String _money(num amount, String currency) {
  final grouped = IndianDigits.of(amount.round());
  final symbol = _currencySymbols[currency.toUpperCase()];
  return symbol == null ? '$currency $grouped' : '$symbol$grouped';
}

/// A SEBI-registered research analyst, from `GET /analysts` (card fields) or
/// `GET /analyst/details` (the same fields plus the profile copy).
@immutable
class Analyst {
  const Analyst({
    required this.id,
    required this.code,
    required this.name,
    required this.sebiRegistrationNo,
    required this.sebiBadge,
    required this.specialization,
    required this.experienceYears,
    required this.researchFocus,
    required this.currency,
    this.mitcUrl,
    this.profileImage,
    this.startingPrice,
    this.renewalPrice,
    this.about,
    this.tradingStyle,
    this.marketsCovered,
  });

  factory Analyst.fromJson(Map<String, dynamic> json) {
    return Analyst(
      id: _asInt(json['id']),
      code: _asString(json['code']),
      name: _asString(json['name']),
      sebiRegistrationNo: _asString(json['sebi_registration_no']),
      sebiBadge: _asString(json['sebi_badge']),
      specialization: _asString(json['specialization']),
      experienceYears: _asInt(json['experience_years']),
      researchFocus: _asString(json['research_focus']),
      currency: _asString(json['currency']).isEmpty
          ? 'INR'
          : _asString(json['currency']),
      mitcUrl: _asStringOrNull(json['mitc_pdf_url'] ?? json['mitc_url']),
      profileImage: _asStringOrNull(json['profile_image']),
      startingPrice: _asIntOrNull(json['starting_price']),
      renewalPrice:
          _asIntOrNull(json['renewal_price']) ??
          _asIntOrNull(json['next_month_price']),
      about: _asStringOrNull(json['about']),
      tradingStyle: _asStringOrNull(json['trading_style']),
      marketsCovered: _asStringOrNull(json['markets_covered']),
    );
  }

  final int id;
  final String code;
  final String name;
  final String sebiRegistrationNo;
  final String sebiBadge;
  final String specialization;
  final int experienceYears;
  final String researchFocus;
  final String currency;

  /// Absolute image URL, or null while the analyst has no portrait.
  final String? mitcUrl;
  final String? profileImage;

  /// Cheapest package price; only present in the list response. This is the
  /// introductory price, i.e. what the first billing cycle costs.
  final int? startingPrice;

  /// Price from the second billing cycle on. The API has no field for it
  /// yet, so it stays null and the renewal row repeats the intro price.
  final int? renewalPrice;

  final String? about;
  final String? tradingStyle;
  final String? marketsCovered;

  String get experienceLabel =>
      experienceYears > 0 ? '$experienceYears+ Years' : '—';

  String? get startingPriceLabel =>
      startingPrice == null ? null : _money(startingPrice!, currency);

  /// Fee chip on the analyst card, e.g. "₹199 / month". The list endpoint
  /// sends no billing period and every package is monthly in this phase;
  /// the exact period comes from the package on the profile screen.
  String? get startingRateLabel {
    final price = startingPriceLabel;
    return price == null ? null : '$price / month';
  }

  /// First billing cycle, e.g. "₹199 / Month".
  String? get introRateLabel {
    final price = startingPriceLabel;
    return price == null ? null : '$price / Month';
  }

  /// Every cycle after the first. Equal to [introRateLabel] until the API
  /// reports a separate renewal price.
  String? get renewalRateLabel {
    final amount = renewalPrice ?? startingPrice;
    return amount == null ? null : '${_money(amount, currency)} / Month';
  }
}

/// A subscription package offered by an analyst.
@immutable
class AnalystPackage {
  const AnalystPackage({
    required this.id,
    required this.analystId,
    required this.code,
    required this.name,
    required this.description,
    required this.price,
    required this.currency,
    required this.aiTokensRequired,
    required this.validityDays,
    this.renewalPrice,
  });

  factory AnalystPackage.fromJson(Map<String, dynamic> json) {
    return AnalystPackage(
      id: _asInt(json['id']),
      analystId: _asInt(json['analyst_id']),
      code: _asString(json['code']),
      name: _asString(json['name']),
      description: _asString(json['description']),
      price: _asInt(json['price']),
      currency: _asString(json['currency']).isEmpty
          ? 'INR'
          : _asString(json['currency']),
      aiTokensRequired: _asInt(json['ai_tokens_required']),
      validityDays: _asInt(json['validity_days']),
      renewalPrice:
          _asIntOrNull(json['renewal_price']) ??
          _asIntOrNull(json['next_month_price']),
    );
  }

  final int id;
  final int analystId;
  final String code;
  final String name;
  final String description;

  /// Rupees, not paise. This is the introductory price — what the first
  /// billing cycle costs.
  final int price;
  final String currency;
  final int aiTokensRequired;
  final int validityDays;

  /// Price from the second billing cycle on, when the API reports one.
  final int? renewalPrice;

  String get priceLabel => _money(price, currency);

  /// What the subscription costs once the intro cycle ends. Equal to
  /// [priceLabel] until the API carries a separate renewal price.
  String get renewalPriceLabel => _money(renewalPrice ?? price, currency);

  String get periodLabel {
    if (validityDays <= 0) return '';
    if (validityDays % 30 != 0) return '$validityDays Days';
    final months = validityDays ~/ 30;
    return months == 1 ? '1 Month' : '$months Months';
  }

  /// The fee as a rate, e.g. "₹199 / month" or "₹499 / 3 months".
  String get rateLabel {
    if (validityDays <= 0) return priceLabel;
    if (validityDays % 30 != 0) return '$priceLabel / $validityDays days';
    final months = validityDays ~/ 30;
    return months == 1 ? '$priceLabel / month' : '$priceLabel / $months months';
  }

  /// First billing cycle as a rate, e.g. "₹199 / Month".
  String get introRateLabel => _rateLabelFor(priceLabel);

  /// Every cycle after the first.
  String get renewalRateLabel => _rateLabelFor(renewalPriceLabel);

  String _rateLabelFor(String amount) {
    if (validityDays <= 0) return amount;
    if (validityDays % 30 != 0) return '$amount / $validityDays Days';
    final months = validityDays ~/ 30;
    return months == 1 ? '$amount / Month' : '$amount / $months Months';
  }

  String get tokensLabel => IndianDigits.of(aiTokensRequired);
}

/// `GET /analyst/details` — profile plus the analyst's active packages.
@immutable
class AnalystDetails {
  const AnalystDetails({required this.analyst, required this.packages});

  factory AnalystDetails.fromJson(Map<String, dynamic> json) {
    final analystJson = json['analyst'];
    final packagesJson = json['packages'];

    return AnalystDetails(
      analyst: Analyst.fromJson(
        analystJson is Map
            ? Map<String, dynamic>.from(analystJson)
            : const <String, dynamic>{},
      ),
      packages: packagesJson is List
          ? packagesJson
                .whereType<Map>()
                .map(
                  (item) =>
                      AnalystPackage.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList()
          : const <AnalystPackage>[],
    );
  }

  final Analyst analyst;
  final List<AnalystPackage> packages;

  AnalystPackage? get defaultPackage =>
      packages.isEmpty ? null : packages.first;
}

/// An analyst subscription row. `replaced` rows appear in the history once a
/// different package is activated.
@immutable
class AnalystSubscription {
  const AnalystSubscription({
    required this.id,
    required this.userId,
    required this.analystId,
    required this.analystPackageId,
    required this.status,
    required this.subscriptionSource,
    required this.price,
    required this.currency,
    required this.aiTokensRequired,
    this.isFollowing = true,
    this.startsAt,
    this.expiresAt,
    this.analystName,
    this.packageName,
  });

  factory AnalystSubscription.fromJson(Map<String, dynamic> json) {
    return AnalystSubscription(
      id: _asInt(json['id']),
      userId: _asInt(json['user_id']),
      analystId: _asInt(json['analyst_id']),
      analystPackageId: _asInt(json['analyst_package_id']),
      status: _asString(json['status']),
      subscriptionSource: _asString(json['subscription_source']),
      price: _asInt(json['price']),
      currency: _asString(json['currency']).isEmpty
          ? 'INR'
          : _asString(json['currency']),
      aiTokensRequired: _asInt(json['ai_tokens_required']),
      // Subscribing follows the analyst automatically, so a payload without
      // the field means the user is following.
      isFollowing: _asBool(json['is_following'], fallback: true),
      startsAt: _asDate(json['starts_at']),
      expiresAt: _asDate(json['expires_at']),
      analystName: _asStringOrNull(json['analyst_name']),
      packageName: _asStringOrNull(json['package_name']),
    );
  }

  AnalystSubscription copyWith({bool? isFollowing}) {
    return AnalystSubscription(
      id: id,
      userId: userId,
      analystId: analystId,
      analystPackageId: analystPackageId,
      status: status,
      subscriptionSource: subscriptionSource,
      price: price,
      currency: currency,
      aiTokensRequired: aiTokensRequired,
      isFollowing: isFollowing ?? this.isFollowing,
      startsAt: startsAt,
      expiresAt: expiresAt,
      analystName: analystName,
      packageName: packageName,
    );
  }

  final int id;
  final int userId;
  final int analystId;
  final int analystPackageId;
  final String status;
  final String subscriptionSource;
  final int price;
  final String currency;
  final int aiTokensRequired;

  /// Whether this analyst's signals are being delivered. Independent of
  /// [status]: unfollowing stops delivery and leaves the subscription active.
  final bool isFollowing;

  final DateTime? startsAt;
  final DateTime? expiresAt;

  /// Only present in the history response.
  final String? analystName;
  final String? packageName;

  bool get isActive =>
      status == 'active' &&
      (expiresAt == null || expiresAt!.isAfter(DateTime.now()));

  String get priceLabel => _money(price, currency);

  String get validTillLabel => _dayLabel(expiresAt);

  String get startedOnLabel => _dayLabel(startsAt);

  static String _dayLabel(DateTime? date) => date == null
      ? '—'
      : '${date.day} ${_monthNames[date.month - 1]} ${date.year}';

  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
}

/// `POST /analyst/subscribe` — the activated subscription with the analyst
/// and package it belongs to.
@immutable
class AnalystSubscriptionReceipt {
  const AnalystSubscriptionReceipt({
    required this.subscription,
    required this.analyst,
    required this.package,
    required this.message,
    this.activeSubscriptionCount,
  });

  factory AnalystSubscriptionReceipt.fromJson(Map<String, dynamic> json) {
    final analystJson = json['analyst'];
    final packageJson = json['package'];
    final subscriptionJson = json['subscription'];

    return AnalystSubscriptionReceipt(
      subscription: AnalystSubscription.fromJson(
        subscriptionJson is Map
            ? Map<String, dynamic>.from(subscriptionJson)
            : const <String, dynamic>{},
      ),
      analyst: analystJson is Map
          ? Analyst.fromJson(Map<String, dynamic>.from(analystJson))
          : null,
      package: packageJson is Map
          ? AnalystPackage.fromJson(Map<String, dynamic>.from(packageJson))
          : null,
      message: _asString(json['message']),
      activeSubscriptionCount: _asIntOrNull(json['active_subscription_count']),
    );
  }

  final AnalystSubscription subscription;
  final Analyst? analyst;
  final AnalystPackage? package;
  final String message;

  /// How many active subscriptions the user holds after this call — 1 or 2.
  /// Authoritative, so it is preferred over counting a locally cached list.
  /// Null when an older backend omits it.
  final int? activeSubscriptionCount;
}

/// `POST /analyst/follow` and `POST /analyst/unfollow` — the follow state the
/// analyst now has. The subscription is untouched either way.
@immutable
class AnalystFollowState {
  const AnalystFollowState({
    required this.userId,
    required this.analystId,
    required this.isFollowing,
    required this.message,
  });

  factory AnalystFollowState.fromJson(Map<String, dynamic> json) {
    return AnalystFollowState(
      userId: _asInt(json['user_id']),
      analystId: _asInt(json['analyst_id']),
      isFollowing: _asBool(json['is_following'], fallback: false),
      message: _asString(json['message']),
    );
  }

  final int userId;
  final int analystId;

  /// The state after the call, and the only thing the button should trust.
  final bool isFollowing;

  /// Server copy, e.g. "Analyst unfollowed. …". May be empty.
  final String message;
}
