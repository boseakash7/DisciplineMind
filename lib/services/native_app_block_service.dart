import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'app_diagnostic_logger.dart';

/// Native app blocking - no package dependency.
/// Uses platform channels to communicate with Kotlin code in the app.
class NativeAppBlockService {
  static const _channel = MethodChannel(
    'com.discipline_mind/app_block_manager',
  );
  static const _overlayChannel = MethodChannel(
    'com.discipline_mind/app_blocking_overlay',
  );

  /// Only installed, launchable entries from the supplied broker catalog.
  Future<Map<String, ({String? label, Uint8List? icon})>> installedBrokers(
    List<String> packages,
  ) async {
    final apps = await _channel.invokeMapMethod<String, Map>(
      'installedBrokers',
      {'packages': packages},
    );
    if (apps == null) throw StateError('Missing broker lookup result');
    return apps.map((id, app) {
      final label = (app['label'] as String?)?.trim();
      return MapEntry(id, (
        label: label == null || label.isEmpty || label == id ? null : label,
        icon: app['icon'] as Uint8List?,
      ));
    });
  }

  /// Block an app by package name.
  Future<bool> blockApp(String packageName) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('blockApp', {
            'packageName': packageName,
          })) ??
          false;
    } catch (e) {
      print('[NativeAppBlock] blockApp failed: $e');
      return false;
    }
  }

  /// Unblock an app by package name.
  Future<bool> unblockApp(String packageName) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('unblockApp', {
            'packageName': packageName,
          })) ??
          false;
    } catch (e) {
      print('[NativeAppBlock] unblockApp failed: $e');
      return false;
    }
  }

  /// Get list of blocked package names.
  Future<List<String>> getBlockedApps() async {
    if (!Platform.isAndroid) return [];
    try {
      final result = await _channel.invokeMethod<List<dynamic>>(
        'getBlockedApps',
      );
      return result?.map((e) => e.toString()).toList() ?? [];
    } catch (e) {
      print('[NativeAppBlock] getBlockedApps failed: $e');
      return [];
    }
  }

  /// Check if app is blocked.
  Future<bool> isAppBlocked(String packageName) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('isAppBlocked', {
            'packageName': packageName,
          })) ??
          false;
    } catch (e) {
      print('[NativeAppBlock] isAppBlocked failed: $e');
      return false;
    }
  }

  /// Start the foreground blocking service.
  Future<bool> startBlockingService() async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('startBlockingService')) ??
          false;
    } catch (e) {
      print('[NativeAppBlock] startBlockingService failed: $e');
      return false;
    }
  }

  /// Stop the blocking service.
  Future<bool> stopBlockingService() async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('stopBlockingService')) ??
          false;
    } catch (e) {
      print('[NativeAppBlock] stopBlockingService failed: $e');
      return false;
    }
  }

  /// Check overlay and usage stats permissions.
  Future<Map<String, bool>> checkPermissions() async {
    if (!Platform.isAndroid) {
      unawaited(
        AppDiagnosticLogger.logPermissions(
          source: 'native permission check',
          platform: Platform.operatingSystem,
          overlay: false,
          usageStats: false,
        ),
      );
      return {'hasOverlayPermission': false, 'hasUsageStatsPermission': false};
    }
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'checkPermissions',
      );
      final permissions = {
        'hasOverlayPermission': result?['hasOverlayPermission'] == true,
        'hasUsageStatsPermission': result?['hasUsageStatsPermission'] == true,
      };
      unawaited(
        AppDiagnosticLogger.logPermissions(
          source: 'native permission check',
          platform: Platform.operatingSystem,
          overlay: permissions['hasOverlayPermission'] ?? false,
          usageStats: permissions['hasUsageStatsPermission'] ?? false,
        ),
      );
      return permissions;
    } catch (e) {
      print('[NativeAppBlock] checkPermissions failed: $e');
      unawaited(
        AppDiagnosticLogger.logPermissions(
          source: 'native permission check failed',
          platform: Platform.operatingSystem,
          overlay: false,
          usageStats: false,
        ),
      );
      return {'hasOverlayPermission': false, 'hasUsageStatsPermission': false};
    }
  }

  /// Request overlay (display over other apps) permission.
  Future<void> requestOverlayPermission() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (e) {
      print('[NativeAppBlock] requestOverlayPermission failed: $e');
    }
  }

  /// Get usage stats for blocked apps (opens, opens when blocked, usage time).
  Future<List<Map<String, dynamic>>> getBlockedAppUsageStats() async {
    if (!Platform.isAndroid) return [];
    try {
      final result = await _channel.invokeMethod<List<dynamic>>(
        'getBlockedAppUsageStats',
      );
      return result?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ??
          [];
    } catch (e) {
      print('[NativeAppBlock] getBlockedAppUsageStats failed: $e');
      return [];
    }
  }

  /// Push tracked usage data to backend.
  /// If [apiUrl] is null, native code uses a dummy endpoint (`https://httpbin.org/post`).
  Future<Map<String, dynamic>> pushBlockedAppUsageStats({
    required String userId,
    String? apiUrl,
  }) async {
    if (!Platform.isAndroid) return {'success': false, 'error': 'Android only'};
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'pushBlockedAppUsageStats',
        {'userId': userId, 'apiUrl': apiUrl},
      );
      return Map<String, dynamic>.from(result ?? const {});
    } catch (e) {
      print('[NativeAppBlock] pushBlockedAppUsageStats failed: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Save userId for native overlay (used for alert check / auto-unblock).
  Future<void> saveUserIdForOverlay(String userId) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('saveUserIdForOverlay', {'userId': userId});
    } catch (e) {
      print('[NativeAppBlock] saveUserIdForOverlay failed: $e');
    }
  }

  /// Read the one-time consent value from the native persistent store.
  Future<bool> hasConsentAccepted() async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('hasConsentAccepted');
      if (result != null) return result;
    } catch (_) {
      // The overlay engine exposes this through its overlay channel instead.
      try {
        return (await _overlayChannel.invokeMethod<bool>(
              'hasConsentAccepted',
            )) ??
            false;
      } catch (e) {
        print('[NativeAppBlock] hasConsentAccepted failed: $e');
      }
    }
    return false;
  }

  /// Persist the one-time consent value in the native store.
  Future<bool> saveConsentAccepted({bool accepted = true}) async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('saveConsentAccepted', {
        'accepted': accepted,
      });
      if (result != null) return result;
    } catch (_) {
      // The overlay engine exposes this through its overlay channel instead.
      try {
        return (await _overlayChannel.invokeMethod<bool>(
              'saveConsentAccepted',
              {'accepted': accepted},
            )) ??
            false;
      } catch (e) {
        print('[NativeAppBlock] saveConsentAccepted failed: $e');
      }
    }
    return false;
  }

  /// Sync monitored trading packages for native usage tracking.
  Future<void> setMonitoredTradingApps(List<String> packages) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('setMonitoredTradingApps', {
        'packages': packages,
      });
    } catch (e) {
      print('[NativeAppBlock] setMonitoredTradingApps failed: $e');
    }
  }

  /// Request usage stats permission.
  Future<void> requestUsageStatsPermission() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('requestUsageStatsPermission');
    } catch (e) {
      print('[NativeAppBlock] requestUsageStatsPermission failed: $e');
    }
  }

  /// Close the blocking overlay (when user switches to our app).
  Future<bool> closeOverlay() async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _overlayChannel.invokeMethod<bool>('closeOverlay')) ??
          false;
    } catch (e) {
      print('[NativeAppBlock] closeOverlay failed: $e');
      return false;
    }
  }

  /// Get current blocked app package (from overlay engine).
  Future<String?> getCurrentBlockedApp() async {
    if (!Platform.isAndroid) return null;
    try {
      final result = await _overlayChannel.invokeMethod<String>(
        'getCurrentBlockedApp',
      );
      return (result != null && result.isNotEmpty) ? result : null;
    } catch (e) {
      print('[NativeAppBlock] getCurrentBlockedApp failed: $e');
      return null;
    }
  }

  /// Close overlay and send the user to the home screen (I WILL CONTROL).
  Future<bool> goHome() async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _overlayChannel.invokeMethod<bool>('goHome')) ?? false;
    } catch (e) {
      print('[NativeAppBlock] goHome failed: $e');
      return false;
    }
  }

  /// Lock-screen status from native /app/state (trade_id present = active trade).
  Future<bool> hasActiveTrade() async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _overlayChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getLockStatus',
      );
      return result?['hasActiveTrade'] == true;
    } catch (e) {
      print('[NativeAppBlock] hasActiveTrade failed: $e');
      return false;
    }
  }

  /// Temporary one-session bypass (Force Unblock). Does not remove app from block list.
  Future<bool> forceUnblockTemporary({String? packageName}) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _overlayChannel.invokeMethod<bool>('forceUnblock', {
            if (packageName != null && packageName.isNotEmpty)
              'package': packageName,
          })) ??
          false;
    } catch (e) {
      print('[NativeAppBlock] forceUnblockTemporary failed: $e');
      return false;
    }
  }

  /// Unblock packages and close overlay (force unblock from overlay).
  Future<bool> unblockAndClose(List<String> packages) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _overlayChannel.invokeMethod<bool>('unblockAndClose', {
            'packages': packages,
          })) ??
          false;
    } catch (e) {
      print('[NativeAppBlock] unblockAndClose failed: $e');
      return false;
    }
  }

  /// Open an installed app by package name (Android only).
  Future<bool> launchApp(String packageName) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('launchApp', {
            'packageName': packageName,
          })) ??
          false;
    } catch (e) {
      print('[NativeAppBlock] launchApp failed: $e');
      return false;
    }
  }
}
