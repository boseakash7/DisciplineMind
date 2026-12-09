import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../model/login_reponse_model.dart';
import 'api/api_reponse.dart';
import 'api/api_services.dart';
import 'api/api_url.dart';

/// Outcome of a `user/session/validate` call.
///
/// [invalid] is deliberately narrow: it means the backend positively stated
/// the stored user no longer exists. Everything else — offline, timeout, 5xx,
/// an unparseable body, an unrecognised code — is [unknown] and must never log
/// anyone out.
enum SessionValidationStatus { valid, invalid, unknown }

class SessionValidationResult {
  const SessionValidationResult._(this.status, {this.user, this.message});

  const SessionValidationResult.valid(Payload? user)
    : this._(SessionValidationStatus.valid, user: user);

  const SessionValidationResult.invalid({String? message})
    : this._(SessionValidationStatus.invalid, message: message);

  const SessionValidationResult.unknown()
    : this._(SessionValidationStatus.unknown);

  final SessionValidationStatus status;

  /// Refreshed user from `payload.user`, merged over the stored one. Null when
  /// the response carried no user object.
  final Payload? user;

  /// Backend-supplied reason, shown to the user on the login screen.
  final String? message;

  bool get isValid => status == SessionValidationStatus.valid;
  bool get isInvalid => status == SessionValidationStatus.invalid;
  bool get isUnknown => status == SessionValidationStatus.unknown;
}

/// Asks the backend whether the locally stored login still corresponds to a
/// real user.
///
/// The app keeps the whole login response in local storage and restores it
/// offline, so an admin deleting the user or resetting the database leaves a
/// device looking logged in forever. This is the check that catches that.
class SessionValidationService {
  /// Code the backend returns when the stored user cannot be resolved.
  static const String sessionInvalidCode = 'SESSION_INVALID';

  /// Shorter than the client's default 10s so a slow network cannot stall the
  /// splash screen. A timeout is an [SessionValidationStatus.unknown], so the
  /// cached session is used and the next resume tries again.
  static const Duration timeout = Duration(seconds: 6);

  ApiService get _api => Get.isRegistered<ApiService>()
      ? Get.find<ApiService>()
      : Get.put(ApiService(), permanent: true);

  Future<SessionValidationResult> validate(LoginResponseModel session) async {
    final stored = session.payload;
    final userId = stored?.id?.trim() ?? '';
    if (stored == null || userId.isEmpty) {
      // Nothing usable is stored, so there is no session to keep.
      return const SessionValidationResult.invalid();
    }

    final fields = <String, String>{
      'user_id': userId,
      // Sent so a reused numeric id after a database reset cannot silently
      // hand this device somebody else's account.
      if ((stored.email ?? '').trim().isNotEmpty) 'email': stored.email!.trim(),
      if ((stored.phone ?? '').trim().isNotEmpty) 'phone': stored.phone!.trim(),
    };

    ApiResponse<dynamic> response;
    try {
      response = await _api
          .postFormData(ApiUrl.sessionValidate, fields)
          .timeout(timeout);
    } catch (e) {
      debugPrint('[SessionValidation] request failed, keeping session: $e');
      return const SessionValidationResult.unknown();
    }

    final body = response.raw;
    if (body == null) {
      // Transport failure or a non-JSON body: cannot conclude anything.
      debugPrint(
        '[SessionValidation] no parseable body, keeping session '
        '(${response.errorMessage})',
      );
      return const SessionValidationResult.unknown();
    }

    final payload = body['payload'];
    final payloadMap = payload is Map
        ? Map<String, dynamic>.from(payload)
        : const <String, dynamic>{};
    final status = body['status']?.toString().trim().toLowerCase();

    if (status == 'ok' && _isTrue(payloadMap['session_valid'])) {
      final userRaw = payloadMap['user'];
      final userMap = userRaw is Map
          ? Map<String, dynamic>.from(userRaw)
          : null;
      return SessionValidationResult.valid(
        userMap == null ? null : _mergeUser(stored, userMap),
      );
    }

    final code = payloadMap['code']?.toString().trim().toUpperCase();
    if (code == sessionInvalidCode) {
      debugPrint('[SessionValidation] session invalid: $code');
      return SessionValidationResult.invalid(
        message: payloadMap['message']?.toString().trim(),
      );
    }

    // `status: ok` without `session_valid`, an unrecognised code, a 5xx body —
    // all ambiguous. Keep the session rather than risk a wrong logout.
    debugPrint(
      '[SessionValidation] inconclusive response, keeping session: $body',
    );
    return const SessionValidationResult.unknown();
  }

  /// Overlays the validated user onto the stored one.
  ///
  /// The validate response is a partial user: it has no `trading_setup_type`,
  /// and its `created_at` is Unix seconds where login sends a formatted
  /// string. Replacing the stored payload outright would wipe the setup type
  /// (which drives [ApiConfig.isZenoAi] and the post-login routing), so only
  /// fields the response actually carries are taken.
  Payload _mergeUser(Payload stored, Map<String, dynamic> json) {
    final incoming = Payload.fromJson(json);
    final hasMindControl = Payload.mindControlActiveKeys.any(
      json.containsKey,
    );

    return Payload(
      id: incoming.id ?? stored.id,
      fullName: incoming.fullName ?? stored.fullName,
      phone: incoming.phone ?? stored.phone,
      email: incoming.email ?? stored.email,
      // Keep the stored format; nothing reads this and the two endpoints
      // disagree on its type.
      createdAt: stored.createdAt ?? incoming.createdAt,
      tradingSetupType: incoming.tradingSetupType ?? stored.tradingSetupType,
      dmtLevelId: incoming.dmtLevelId ?? stored.dmtLevelId,
      dmtLevelCode: incoming.dmtLevelCode ?? stored.dmtLevelCode,
      isMindControllActive: hasMindControl
          ? incoming.isMindControllActive
          : stored.isMindControllActive,
    );
  }

  static bool _isTrue(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final normalized = value?.toString().trim().toLowerCase();
    return normalized == '1' || normalized == 'true';
  }
}
