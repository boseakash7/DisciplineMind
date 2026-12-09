import 'dart:async';

import 'package:flutter/foundation.dart';

import '../common/common.dart';
import '../model/login_reponse_model.dart';
import 'local_db.dart';
import 'session_validation_service.dart';

/// Keeps the locally stored login in step with the server.
///
/// The app restores its session from local storage without asking the backend,
/// so a user deleted by an admin — or a database reset — would otherwise stay
/// logged in indefinitely. This checks `user/session/validate` at startup, on
/// every resume, and on a slow interval while the app is open, and logs out
/// only when the backend positively says the user is gone.
///
/// Every path funnels through [forceLogout] so a startup check, a resume, the
/// interval timer and a manual logout cannot diverge in what they clean up.
class SessionGuard {
  SessionGuard._();

  static final SessionGuard instance = SessionGuard._();

  /// Safety net behind the startup and resume checks.
  static const Duration checkInterval = Duration(minutes: 2);

  /// Ignore a resume that lands right after another check; backgrounding and
  /// foregrounding repeatedly should not hammer the endpoint.
  static const Duration minCheckGap = Duration(seconds: 20);

  final SessionValidationService _service = SessionValidationService();
  final LocalStorageService _storage = LocalStorageService();

  Timer? _timer;
  bool _checking = false;
  bool _loggingOut = false;
  DateTime? _lastCheck;

  bool get isRunning => _timer != null;

  /// Starts the interval check. Call after a login, a signup, or a restored
  /// session. Safe to call repeatedly.
  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(checkInterval, (_) => unawaited(checkNow()));
    if (kDebugMode) {
      debugPrint('[SessionGuard] started (${checkInterval.inMinutes}m)');
    }
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Hook for the app lifecycle observer.
  void onAppResumed() {
    unawaited(checkNow());
  }

  /// Validates the stored session, logging out when it is positively invalid.
  ///
  /// Returns the outcome so callers can branch; everything that is not
  /// [SessionValidationStatus.invalid] leaves the session alone.
  Future<SessionValidationStatus> checkNow({bool force = false}) async {
    if (_checking || _loggingOut) return SessionValidationStatus.unknown;

    final session = _storage.getUserSession();
    if (session?.payload?.id == null) {
      // Nobody is logged in — e.g. the user is on the OTP screen.
      stop();
      return SessionValidationStatus.unknown;
    }

    final last = _lastCheck;
    if (!force && last != null && DateTime.now().difference(last) < minCheckGap) {
      return SessionValidationStatus.unknown;
    }

    _checking = true;
    try {
      final result = await validateStoredSession(session!);
      return result.status;
    } finally {
      _checking = false;
    }
  }

  /// Runs one validation and applies its outcome.
  ///
  /// Exposed for the splash screen, which already holds the stored session and
  /// has to wait for the answer before routing the user.
  Future<SessionValidationResult> validateStoredSession(
    LoginResponseModel session,
  ) async {
    _lastCheck = DateTime.now();
    final result = await _service.validate(session);

    if (result.isInvalid) {
      await forceLogout(message: result.message);
      return result;
    }

    if (result.isValid && result.user != null) {
      // Keep the cached profile fresh: level, name and mind-control state can
      // all change server side between launches.
      final refreshed = LoginResponseModel(
        status: session.status ?? 'ok',
        payload: result.user,
      );
      _storage.saveUserSession(refreshed);
      Common.userData.value = refreshed;
    }

    return result;
  }

  /// Clears the local session because the server no longer recognises it.
  ///
  /// Skips `user/logout` on purpose — the server-side user may already be
  /// deleted, and the local session must be cleared whatever that call would
  /// have returned.
  Future<void> forceLogout({String? message}) async {
    if (_loggingOut) return;
    _loggingOut = true;
    stop();
    try {
      await Common.logout(
        notifyBackend: false,
        message: message?.trim().isNotEmpty == true
            ? message!.trim()
            : 'Your session is no longer valid. Please sign in again.',
      );
    } finally {
      _loggingOut = false;
    }
  }
}
