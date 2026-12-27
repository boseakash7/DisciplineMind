import 'package:discipline_mind/common/common.dart';
import 'package:get_storage/get_storage.dart';

enum ApiEnvironment { v2Test, phase5 }

class ApiConfig {
  // static const String _baseUrl = "https://api.disciplinedminds.in/api/"; //LIVE
   static const String _baseUrl = "https://staging-api.disciplinedminds.in/api/"; //Staging
// static const String _baseUrl = "https://v2-api.disciplinedminds.in/api/";
static const String _v2TestUrl = "${_baseUrl}v2test/";
static const String _phase5Url = _baseUrl;

  static String get v2TestBaseUrl => _v2TestUrl;
  static String get phase5BaseUrl => _phase5Url;

  /// Whether this build talks to the staging API, read from [_baseUrl].
  static bool get isStaging => isStagingUrl(_baseUrl);

  static bool isStagingUrl(String url) =>
      Uri.parse(url).host.split('.').first.startsWith('staging');

  /// Website root for the public documents — privacy policy, terms, risk
  /// disclosure — derived from whichever API host [_baseUrl] points at, so
  /// switching environment up there switches these links with it and a
  /// staging build never opens the live documents.
  ///
  /// The API host carries an `api` label the website does not:
  /// `api.…` → `…`, `staging-api.…` → `staging.…`, `v2-api.…` → `v2.…`.
  static String get siteBaseUrl {
    final host = Uri.parse(_baseUrl).host;
    final labels = host.split('.');
    if (labels.length < 2) return 'https://$host';

    // 'staging-api' -> 'staging', 'api' -> '', 'v2-api' -> 'v2'
    final prefix = labels.first
        .replaceAll(RegExp(r'-?\bapi\b-?'), '')
        .replaceAll(RegExp(r'^-|-$'), '');
    final domain = labels.skip(1).join('.');

    return prefix.isEmpty
        ? 'https://$domain'
        : 'https://$prefix.$domain';
  }

  static String? activeSetupType;

  static bool get isZenoAi {
    String? setupType =
        activeSetupType ?? Common.userData.value?.payload?.tradingSetupType;
    if (setupType == null) {
      final storedData = GetStorage().read<Map<String, dynamic>>('userData');
      if (storedData != null && storedData['payload'] != null) {
        setupType = storedData['payload']['trading_setup_type']?.toString();
      }
    }
    return setupType == 'zeno_ai_signals';
  }

  static String getBaseUrl(String endpoint) {
    // Only these APIs use the live /api/v2test/ route. Every other API uses
    // the live /api/ route.
    const v2Endpoints = [
      'user/send-otp',
      'user/verify-otp',
      'user/register',
      'user/login',
      'process/instruments',
      'process/setup',
      'process/fetch',
      'process/edit',
      'process/update-broking-app',
      'user/mind-control-active',
    ];

    final isV2 = v2Endpoints.any((e) => endpoint.contains(e));
    if (isV2) return _v2TestUrl;

    return _phase5Url;
  }

  /// Builds every API URL from the centralized live base URLs.
  ///
  /// [environment] is used only by intentional fallback calls that need to
  /// target a specific API generation.
  static String buildUrl(String endpoint, {ApiEnvironment? environment}) {
    // Keep compatibility for any non-API absolute URL passed by a caller.
    if (endpoint.startsWith('http://') || endpoint.startsWith('https://')) {
      return endpoint;
    }

    final baseUrl = switch (environment) {
      ApiEnvironment.v2Test => _v2TestUrl,
      ApiEnvironment.phase5 => _phase5Url,
      null => getBaseUrl(endpoint),
    };
    final normalizedEndpoint = endpoint.startsWith('/')
        ? endpoint.substring(1)
        : endpoint;
    return '$baseUrl$normalizedEndpoint';
  }

  static String get baseUrl => getBaseUrl("");

  static Map<String, String> defaultHeaders = {
    "Content-Type": "application/json",
  };
}
