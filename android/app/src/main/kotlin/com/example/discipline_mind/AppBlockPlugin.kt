package com.discipline.mind

import android.app.AppOpsManager
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Native app blocking - handles block/unblock and permissions.
 * No external package dependency.
 */
class AppBlockPlugin(private val activity: android.app.Activity) : MethodChannel.MethodCallHandler {

    fun attachTo(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "com.discipline_mind/app_block_manager")
            .setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val ctx = activity.applicationContext
        when (call.method) {
            "installedBrokers" -> {
                val packages = call.argument<List<String>>("packages").orEmpty()
                thread(name = "broker-lookup") {
                    try {
                        result.success(installedBrokers(ctx.packageManager, packages))
                    } catch (e: Exception) {
                        result.error("BROKER_LOOKUP", "Unable to check installed apps", null)
                    }
                }
            }
            "blockApp" -> {
                val packageName = call.argument<String>("packageName")
                if (packageName != null) {
                    AppManager.blockApp(ctx, packageName)
                    result.success(true)
                } else {
                    result.error("ERROR", "packageName required", null)
                }
            }
            "unblockApp" -> {
                val packageName = call.argument<String>("packageName")
                if (packageName != null) {
                    AppManager.unblockApp(ctx, packageName)
                    result.success(true)
                } else {
                    result.error("ERROR", "packageName required", null)
                }
            }
            "getBlockedApps" -> {
                result.success(AppManager.getBlockedAppsList())
            }
            "isAppBlocked" -> {
                val packageName = call.argument<String>("packageName")
                if (packageName != null) {
                    result.success(AppManager.isAppBlocked(packageName))
                } else {
                    result.error("ERROR", "packageName required", null)
                }
            }
            "startBlockingService" -> {
                AppManager.startBlockingService(ctx)
                result.success(true)
            }
            "stopBlockingService" -> {
                AppManager.stopBlockingService(ctx)
                result.success(true)
            }
            "checkPermissions" -> {
                result.success(mapOf(
                    "hasOverlayPermission" to isOverlayPermissionGranted(),
                    "hasUsageStatsPermission" to isUsageStatsEnabled()
                ))
            }
            "requestOverlayPermission" -> {
                requestOverlayPermission()
                result.success(true)
            }
            "requestUsageStatsPermission" -> {
                requestUsageStatsPermission()
                result.success(true)
            }
            "saveUserIdForOverlay" -> {
                val userId = call.argument<String>("userId")
                if (userId != null) {
                    AppManager.saveUserIdForOverlay(ctx, userId)
                    result.success(true)
                } else {
                    result.error("ERROR", "userId required", null)
                }
            }
            "setMonitoredTradingApps" -> {
                @Suppress("UNCHECKED_CAST")
                val packages = call.argument<List<String>>("packages")
                if (packages != null) {
                    AppManager.saveMonitoredTradingApps(ctx, packages)
                    result.success(true)
                } else {
                    result.error("ERROR", "packages list required", null)
                }
            }
            "hasConsentAccepted" -> {
                result.success(AppManager.hasConsentAccepted(ctx))
            }
            "saveConsentAccepted" -> {
                val accepted = call.argument<Boolean>("accepted") ?: true
                result.success(AppManager.saveConsentAccepted(ctx, accepted))
            }
            "getBlockedAppUsageStats" -> {
                val packages = AppManager.getMonitoredTradingApps(ctx).toList()
                val list = AppUsageTracker.getAllUsage(ctx, packages)
                result.success(list.map { mapOf(
                    "packageName" to it["packageName"],
                    "openCount" to it["openCount"],
                    "openedWhenBlockedCount" to it["openedWhenBlockedCount"],
                    "usageTimeMs" to it["usageTimeMs"],
                    "totalUsageTimeMs" to it["totalUsageTimeMs"]
                ) })
            }
            "pushBlockedAppUsageStats" -> {
                val packages = AppManager.getMonitoredTradingApps(ctx).toList()
                val userId = call.argument<String>("userId")
                val apiUrl = call.argument<String>("apiUrl")
                val response = AppUsageTracker.pushAllUsageToBackend(
                    context = ctx,
                    packages = packages,
                    userId = userId,
                    apiUrl = apiUrl
                )
                result.success(response)
            }
            "launchApp" -> {
                val packageName = call.argument<String>("packageName")
                if (packageName != null) {
                    val pm = ctx.packageManager
                    val launchIntent = pm.getLaunchIntentForPackage(packageName)
                    if (launchIntent != null) {
                        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        ctx.startActivity(launchIntent)
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                } else {
                    result.error("ERROR", "packageName required", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    fun isOverlayPermissionGranted(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(activity)
        } else {
            true
        }
    }

    private fun requestOverlayPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(activity)) {
            val intent = Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:${activity.packageName}")
            )
            activity.startActivityForResult(intent, 1234)
        }
    }

    fun isUsageStatsEnabled(): Boolean {
        val appOps = activity.getSystemService(android.content.Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                activity.packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                activity.packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun requestUsageStatsPermission() {
        val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
        activity.startActivityForResult(intent, 1237)
    }

    // Query only the supplied catalog IDs, never the device's entire app list.
    @Suppress("DEPRECATION")
    private fun installedBrokers(pm: PackageManager, packages: List<String>) =
        buildMap<String, Map<String, Any?>> {
            for (id in packages) {
                val app = try {
                    pm.getApplicationInfo(id, 0)
                } catch (_: PackageManager.NameNotFoundException) {
                    continue
                }
                if (!app.enabled || app.packageName != id || pm.getLaunchIntentForPackage(id) == null) continue

                val label = runCatching { app.loadLabel(pm).toString().trim() }.getOrNull()
                val icon = runCatching {
                    val drawable = app.loadIcon(pm).mutate()
                    val bitmap = Bitmap.createBitmap(120, 120, Bitmap.Config.ARGB_8888)
                    drawable.setBounds(0, 0, bitmap.width, bitmap.height)
                    drawable.draw(Canvas(bitmap))
                    val bytes = ByteArrayOutputStream()
                    bitmap.compress(Bitmap.CompressFormat.PNG, 100, bytes)
                    bytes.toByteArray()
                }.getOrNull()
                put(id, mapOf("label" to label, "icon" to icon))
            }
        }
}
