import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:discipline_mind/services/app_diagnostic_logger.dart';

/// Handles FCM and local notifications: shows notification when app is open (foreground)
/// and triggers callback to refresh data (e.g. user alerts).
class NotificationHandler {
  NotificationHandler._();

  static final NotificationHandler _instance = NotificationHandler._();
  static NotificationHandler get instance => _instance;

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  bool _localInited = false;
  bool _firebaseInited = false;

  /// Drives the in-app notification permission badge.
  static final ValueNotifier<bool> notificationPermissionRequired =
      ValueNotifier<bool>(false);
  static final ValueNotifier<bool> notificationPermissionRequesting =
      ValueNotifier<bool>(false);

  static const AndroidNotificationChannel _defaultChannel =
      AndroidNotificationChannel(
        'zeno_ai_alerts',
        'Price Alerts',
        description: 'Notifications for price alerts',
        importance: Importance.high,
        playSound: true,
      );
  static const AndroidNotificationChannel _tradeOpportunityChannel =
      AndroidNotificationChannel(
        'zeno_ai_trade_opportunities',
        'Trade Opportunities',
        description: 'Notifications for new trade opportunities',
        importance: Importance.high,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('trade_opportunity'),
      );
  // Backend still sends the Phase 4 channel id on some notification paths.
  // Keep this channel so Android does not fall back to the default channel.
  static const AndroidNotificationChannel _legacyTradeOpportunityChannel =
      AndroidNotificationChannel(
        'discipline_mind_trade_opportunities',
        'Trade Opportunities',
        description: 'Notifications for new trade opportunities',
        importance: Importance.high,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('trade_opportunity'),
      );

  /// Called when a notification is received (foreground, background tap, or opened from terminated).
  static void Function()? onNotificationReceived;

  /// Called with notification data before the legacy refresh callback.
  static void Function(Map<String, dynamic> data)? onNotificationDataReceived;

  /// Called only when the user taps/opens a notification.
  static void Function(Map<String, dynamic> data)? onNotificationOpened;

  /// True while the chat tab is the currently visible tab.
  ///
  /// Notification data is still delivered while this is true so the chat can
  /// refresh; only foreground notification presentation is suppressed.
  static bool _isChatScreenVisible = false;

  static bool get isChatScreenVisible => _isChatScreenVisible;

  static Future<void> setChatScreenVisible(bool visible) async {
    if (_isChatScreenVisible == visible) return;
    _isChatScreenVisible = visible;

    // iOS controls foreground notification presentation at the FCM level.
    if (!Platform.isIOS) return;
    try {
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: !visible,
        badge: !visible,
        sound: !visible,
      );
    } catch (_) {
      // Notification presentation must never affect the chat screen.
    }
  }

  // Set when user taps a DMT score notification (or opens it from terminated state).
  // ChatScreen reads this flag to auto-open the DMT score popup.
  static bool _dmtScoreAutoOpenPending = false;
  static String? _dmtScoreAutoOpenScoreDate;

  static bool get dmtScoreAutoOpenPending => _dmtScoreAutoOpenPending;

  static String? get dmtScoreAutoOpenScoreDate => _dmtScoreAutoOpenScoreDate;

  static void clearDmtScoreAutoOpen() {
    _dmtScoreAutoOpenPending = false;
    _dmtScoreAutoOpenScoreDate = null;
  }

  /// Silent, data-only refresh signal for the watchlist / BM auto-actions.
  ///
  /// The backend completes a watchlist action for the user and announces it
  /// with this type. It carries no `notification` payload and must never be
  /// surfaced to the user — it only tells the app to re-read server state.
  static const String watchlistAutoRefreshType = 'watchlist_auto_refresh';

  static String _notificationType(Map<String, dynamic> data) =>
      (data['type'] ??
              data['notification_type'] ??
              data['message_type'] ??
              data['event'] ??
              data['category'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();

  static bool isWatchlistAutoRefresh(Map<String, dynamic> data) =>
      _notificationType(data) == watchlistAutoRefreshType;

  static void _maybeMarkDmtScoreAutoOpen(Map<String, dynamic> data) {
    final type =
        (data['type'] ?? data['notification_type'] ?? data['category'] ?? '')
            .toString()
            .toLowerCase();
    if (type != 'dmt_score') return;
    _dmtScoreAutoOpenPending = true;
    _dmtScoreAutoOpenScoreDate =
        data['score_date']?.toString() ?? data['scoreDate']?.toString();
  }

  /// Initialize FCM and local notifications. Call from main() after Firebase.initializeApp().
  static Future<void> initialize() async {
    final handler = instance;

    await handler._initLocalNotifications();
    await handler._initFirebaseMessaging();
    await handler._requestPermissions();
  }

  /// Call after first frame when Get/context is ready (e.g. for getInitialMessage).
  static void onAppReady() {
    instance._checkInitialMessage();
  }

  /// Request notification permission (FCM + Android 13+). Call from splash screen.
  static Future<void> requestPermissions({
    bool openSettingsIfStillDenied = false,
  }) async {
    if (notificationPermissionRequesting.value) return;
    notificationPermissionRequesting.value = true;
    final handler = instance;
    try {
      // Ensure local notifications are initialized before asking Android runtime permission.
      await handler._initLocalNotifications();
      // Ensure FCM is ready as well (safe no-op if already initialized).
      await handler._initFirebaseMessaging();
      await handler._requestPermissions();
      if (openSettingsIfStillDenied &&
          notificationPermissionRequired.value) {
        debugPrint(
          'Notifications are still disabled; opening app notification settings.',
        );
        await openAppSettings();
      }
    } finally {
      notificationPermissionRequesting.value = false;
    }
  }

  /// Re-checks the effective notification permission after returning from
  /// system settings or after a permission request.
  static Future<void> refreshPermissionStatus() async {
    try {
      final settings = await FirebaseMessaging.instance.getNotificationSettings();
      var enabled =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;

      if (Platform.isAndroid) {
        final androidPlugin = instance._localNotifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        enabled = await androidPlugin?.areNotificationsEnabled() ?? enabled;
      }

      notificationPermissionRequired.value = !enabled;
    } catch (e) {
      debugPrint('Notification permission status check failed: $e');
    }
  }

  Future<void> _initLocalNotifications() async {
    if (_localInited) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestSoundPermission: true,
      requestBadgePermission: true,
    );
    const settings = InitializationSettings(android: android, iOS: darwin);

    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    if (Platform.isAndroid) {
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_defaultChannel);
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_tradeOpportunityChannel);
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_legacyTradeOpportunityChannel);
      if (kDebugMode) {
        debugPrint(
          '[NotificationSound] channels created: '
          '${_defaultChannel.id}, ${_tradeOpportunityChannel.id}, '
          '${_legacyTradeOpportunityChannel.id}; '
          'customSound=trade_opportunity',
        );
      }
    }
    _localInited = true;
  }

  static void _onNotificationTapped(NotificationResponse response) {
    // Local notifications provide the payload on tap.
    try {
      final payload = response.payload;
      if (payload != null && payload.isNotEmpty) {
        final decoded = jsonDecode(payload);
        if (decoded is Map) {
          final data = decoded.map((k, v) => MapEntry(k.toString(), v));
          instance._notifyNotificationReceived(data);
          onNotificationOpened?.call(data);
        }
      }
    } catch (_) {
      // Ignore payload parse issues.
    }
    onNotificationReceived?.call();
  }

  Future<void> _initFirebaseMessaging() async {
    if (_firebaseInited) return;
    // Show notification when app is in foreground (Android: we show via local; iOS: system can show)
    if (Platform.isIOS) {
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: !_isChatScreenVisible,
            badge: !_isChatScreenVisible,
            sound: !_isChatScreenVisible,
          );
    }

    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _logNotificationData(source: 'onMessageOpenedApp', message: message);
      _notifyNotificationReceived(
        message.data,
        notificationKey: message.messageId ?? message.hashCode.toString(),
      );
      onNotificationOpened?.call(Map<String, dynamic>.from(message.data));
    });
    _firebaseInited = true;
  }

  /// When app is in foreground, FCM does not show system notification on Android — show local instead.
  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    _logNotificationData(source: 'onMessage', message: message);
    _notifyNotificationReceived(
      message.data,
      notificationKey: message.messageId ?? message.hashCode.toString(),
    );

    // A silent refresh signal carries no notification payload. The Android
    // branch below falls back to a generic title/body when one is missing, so
    // without this the user would see a stray banner for a background refresh.
    if (isWatchlistAutoRefresh(message.data)) {
      if (kDebugMode) {
        debugPrint(
          '[Notification] silent $watchlistAutoRefreshType handled, '
          'no notification shown',
        );
      }
      return;
    }

    if (Platform.isAndroid) {
      if (_isChatScreenVisible) {
        if (kDebugMode) {
          debugPrint(
            '[Notification] foreground notification suppressed while chat is open',
          );
        }
        return;
      }

      final notification = message.notification;
      final title = notification?.title ?? 'Zeno AI';
      final body = notification?.body ?? 'You have a new alert update';
      final requestedChannelId = _requestedAndroidChannelId(message);
      final isTradeOpportunity = _isNewTradeOpportunity(message);
      final channel = requestedChannelId == _legacyTradeOpportunityChannel.id
          ? _legacyTradeOpportunityChannel
          : (isTradeOpportunity ? _tradeOpportunityChannel : _defaultChannel);
      final hasCustomSound =
          channel.id == _tradeOpportunityChannel.id ||
          channel.id == _legacyTradeOpportunityChannel.id;

      if (kDebugMode) {
        debugPrint(
          '[NotificationSound] foreground receive: '
          'messageId=${message.messageId} '
          'requestedChannel=${requestedChannelId ?? '<none>'} '
          'selectedChannel=${channel.id} '
          'isTradeOpportunity=$isTradeOpportunity '
          'customSound=$hasCustomSound '
          'data=${message.data}',
        );
      }

      try {
        await _localNotifications.show(
          message.hashCode,
          title,
          body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              channel.id,
              channel.name,
              channelDescription: channel.description,
              importance: Importance.high,
              priority: Priority.high,
              icon: '@mipmap/ic_launcher',
              playSound: true,
              sound: hasCustomSound
                  ? const RawResourceAndroidNotificationSound(
                      'trade_opportunity',
                    )
                  : null,
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            ),
          ),
          payload: jsonEncode({
            ...message.data,
            '_notification_key':
                message.messageId ?? message.hashCode.toString(),
          }),
        );
        if (kDebugMode) {
          debugPrint(
            '[NotificationSound] foreground notification shown successfully '
            'on channel=${channel.id}',
          );
        }
      } catch (e, stack) {
        if (kDebugMode) {
          debugPrint('[NotificationSound] show failed: $e\n$stack');
        }
      }
    }
  }

  void _notifyNotificationReceived(
    Map<String, dynamic> data, {
    String? notificationKey,
  }) {
    final normalized = Map<String, dynamic>.from(data);
    if (notificationKey != null && notificationKey.isNotEmpty) {
      normalized['_notification_key'] = notificationKey;
    }
    _maybeMarkDmtScoreAutoOpen(normalized);
    onNotificationDataReceived?.call(normalized);
    onNotificationReceived?.call();
  }

  bool _isNewTradeOpportunity(RemoteMessage message) {
    final data = message.data;
    final type =
        (data['type'] ??
                data['notification_type'] ??
                data['event'] ??
                data['category'] ??
                '')
            .toString()
            .toLowerCase();
    final isTradeFlag = data['is_new_trade_opportunity']
        ?.toString()
        .toLowerCase();

    return type == 'new_trade_opportunity' || isTradeFlag == 'true';
  }

  String? _requestedAndroidChannelId(RemoteMessage message) {
    final notificationChannelId = message.notification?.android?.channelId
        ?.trim();
    if (notificationChannelId != null && notificationChannelId.isNotEmpty) {
      return notificationChannelId;
    }

    final dataChannelId =
        (message.data['channel_id'] ??
                message.data['channelId'] ??
                message.data['android_channel_id'] ??
                '')
            .toString()
            .trim();
    return dataChannelId.isEmpty ? null : dataChannelId;
  }

  void _logNotificationData({
    required String source,
    required RemoteMessage message,
  }) {
    final isTrade = _isNewTradeOpportunity(message);
    unawaited(
      AppDiagnosticLogger.logNotification(
        source: source,
        messageId: message.messageId,
        title: message.notification?.title,
        body: message.notification?.body,
        data: {
          ...message.data,
          'isTradeOpportunity': isTrade,
          'androidChannel': _requestedAndroidChannelId(message),
        },
      ),
    );

    if (!kDebugMode) return;
    debugPrint(
      'FCM[$source] messageId=${message.messageId} '
      'title=${message.notification?.title} '
      'body=${message.notification?.body} '
      'androidChannel=${_requestedAndroidChannelId(message)} '
      'isTradeOpportunity=$isTrade '
      'data=${message.data}',
    );
  }

  Future<void> _requestPermissions() async {
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    debugPrint('FCM permission status: ${settings.authorizationStatus}');
    unawaited(
      AppDiagnosticLogger.log(
        event: 'NOTIFICATION_PERMISSION',
        data: {
          'Authorization Status': settings.authorizationStatus.name,
          'Platform': Platform.operatingSystem,
        },
      ),
    );

    if (Platform.isAndroid) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      if (androidPlugin == null) {
        debugPrint('Android notifications plugin is null');
      } else {
        final enabled = await androidPlugin.areNotificationsEnabled() ?? true;
        debugPrint('Notifications enabled before request: $enabled');

        if (!enabled) {
          final granted = await androidPlugin.requestNotificationsPermission();
          debugPrint('Android runtime permission result: $granted');
        }

        final enabledAfter =
            await androidPlugin.areNotificationsEnabled() ?? false;
        debugPrint('Notifications enabled after request: $enabledAfter');
        unawaited(
          AppDiagnosticLogger.log(
            event: 'NOTIFICATION_PERMISSION',
            data: {
              'Platform': Platform.operatingSystem,
              'Notifications Enabled': enabledAfter ? 'ENABLED' : 'DISABLED',
            },
          ),
        );
      }
    }

    await refreshPermissionStatus();
  }

  void _checkInitialMessage() {
    FirebaseMessaging.instance.getInitialMessage().then((
      RemoteMessage? message,
    ) {
      if (message != null) {
        _logNotificationData(source: 'getInitialMessage', message: message);
        _notifyNotificationReceived(
          message.data,
          notificationKey: message.messageId ?? message.hashCode.toString(),
        );
        onNotificationOpened?.call(Map<String, dynamic>.from(message.data));
      }
    });
  }

  static const String tradeAlertsTopic = 'trade_alerts';
  static const String dmtScoreTopic = 'dmt_score';

  /// Subscribe to FCM topics. Call on login.
  static Future<void> subscribeToTradeAlerts() async {
    try {
      await FirebaseMessaging.instance.subscribeToTopic(tradeAlertsTopic);
      await FirebaseMessaging.instance.subscribeToTopic(dmtScoreTopic);
      if (kDebugMode) {
        debugPrint(
          'Subscribed to FCM topics: $tradeAlertsTopic, $dmtScoreTopic',
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Subscribe to FCM topics failed: $e');
    }
  }

  /// Unsubscribe from FCM topics. Call on logout.
  static Future<void> unsubscribeFromTradeAlerts() async {
    try {
      await FirebaseMessaging.instance.unsubscribeFromTopic(tradeAlertsTopic);
      await FirebaseMessaging.instance.unsubscribeFromTopic(dmtScoreTopic);
      if (kDebugMode) {
        debugPrint(
          'Unsubscribed from FCM topics: $tradeAlertsTopic, $dmtScoreTopic',
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Unsubscribe from FCM topics failed: $e');
    }
  }
}
