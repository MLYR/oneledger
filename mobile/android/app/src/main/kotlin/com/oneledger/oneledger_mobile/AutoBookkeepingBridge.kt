package com.oneledger.oneledger_mobile

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import androidx.core.app.NotificationManagerCompat
import com.oneledger.oneledger_mobile.autobookkeeping.AutoBookkeepingPipeline
import com.oneledger.oneledger_mobile.autobookkeeping.AutoConfigState
import com.oneledger.oneledger_mobile.autobookkeeping.AutoEventHub
import com.oneledger.oneledger_mobile.autobookkeeping.FloatingCaptureBallService
import com.oneledger.oneledger_mobile.autobookkeeping.MlKitOcrRecognizer
import com.oneledger.oneledger_mobile.autobookkeeping.NativeAutoStore
import com.oneledger.oneledger_mobile.autobookkeeping.NativeSmartMatcher
import com.oneledger.oneledger_mobile.autobookkeeping.ParseOutcome
import com.oneledger.oneledger_mobile.autobookkeeping.PaymentPageParser
import com.oneledger.oneledger_mobile.autobookkeeping.ScreenCaptureActivity
import com.oneledger.oneledger_mobile.autobookkeeping.CrossChannelDedup
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 自动记账跨端桥接器（MethodChannel + EventChannel）。
 *
 * 关键生命周期约束：`dispose()` 仅注销 Flutter 通道回调，绝不销毁原生采集服务或正在展示的确认浮卡。
 */
class AutoBookkeepingBridge(
    context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME)

    init {
        NativeAutoStore.init(appContext)
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPermissions" -> result.success(queryPermissions())
            "openAccessibilitySettings" -> {
                openSettingsIntent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                result.success(true)
            }
            "openNotificationListenerSettings" -> {
                openSettingsIntent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                result.success(true)
            }
            "openOverlaySettings" -> {
                openOverlayPermissionSettings()
                result.success(true)
            }
            "openBatteryOptimizationSettings" -> {
                openBatteryOptimizationSettings()
                result.success(true)
            }
            "openNotificationSettings" -> {
                openAppNotificationSettings()
                result.success(true)
            }
            "syncSnapshot" -> {
                val args = call.arguments as? Map<*, *>
                if (args != null) NativeAutoStore.saveSnapshotFromMap(appContext, args)
                result.success(true)
            }
            "syncOverlayTheme" -> {
                val args = call.arguments as? Map<*, *>
                if (args != null) NativeAutoStore.saveOverlayThemeFromMap(appContext, args)
                result.success(true)
            }
            "getAutoConfig" -> result.success(NativeAutoStore.getConfig(appContext).toWireMap())
            "setAutoConfig" -> handleSetAutoConfig(call.arguments as? Map<*, *>, result)
            "drainConfirmedQueue" -> result.success(NativeAutoStore.drainConfirmedQueue(appContext))
            "getCaptureHistory" -> result.success(NativeAutoStore.getCaptureHistory(appContext))
            "getDiagnostics" -> result.success(NativeAutoStore.getDiagnostics(appContext))
            "clearDiagnostics" -> {
                NativeAutoStore.clearDiagnostics(appContext)
                result.success(true)
            }
            "consumePendingEditDraft" -> result.success(NativeAutoStore.consumePendingEditDraft(appContext))
            "triggerScreenCaptureOcr" -> {
                appContext.startActivity(ScreenCaptureActivity.createIntent(appContext))
                result.success(true)
            }
            "recognizeImageFile" -> handleRecognizeImageFile(call.argument<String>("path").orEmpty(), result)
            "showQuickConfirmOverlay" -> {
                val args = call.arguments as? Map<*, *>
                val shown = if (args != null) QuickConfirmOverlayManager.showLegacyMap(appContext, args) else false
                result.success(shown)
            }
            "hideQuickConfirmOverlay" -> {
                QuickConfirmOverlayManager.hide()
                result.success(null)
            }
            "getPendingEvents" -> result.success(AutoEventHub.peekPendingEvents())
            "clearPendingEvents" -> {
                AutoEventHub.clearPendingEvents()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        AutoEventHub.attachSink(events)
    }

    override fun onCancel(arguments: Any?) {
        AutoEventHub.attachSink(null)
    }

    /** 仅解绑通道监听，不干扰原生服务与当前展示中的确认浮卡。 */
    fun dispose() {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        AutoEventHub.attachSink(null)
    }

    private fun handleSetAutoConfig(args: Map<*, *>?, result: MethodChannel.Result) {
        if (args == null) {
            result.success(NativeAutoStore.getConfig(appContext).toWireMap())
            return
        }
        val prev = NativeAutoStore.getConfig(appContext)
        val requestedBall = args["floatingBallEnabled"] as? Boolean ?: prev.floatingBallEnabled
        val ballActuallyRunning = FloatingCaptureBallService.syncEnabled(appContext, requestedBall)
        val next = AutoConfigState(
            masterEnabled = args["masterEnabled"] as? Boolean ?: prev.masterEnabled,
            recognizeBillDetail = args["recognizeBillDetail"] as? Boolean ?: prev.recognizeBillDetail,
            floatingBallEnabled = if (requestedBall && !ballActuallyRunning) false else requestedBall,
            defaultAccountId = if (args.containsKey("defaultAccountId")) {
                args["defaultAccountId"]?.toString()?.takeIf { it.isNotBlank() }
            } else {
                prev.defaultAccountId
            },
            autoDismissSec = (args["autoDismissSec"] as? Number)?.toInt()?.coerceIn(8, 60) ?: prev.autoDismissSec,
        )
        NativeAutoStore.saveConfig(appContext, next)
        result.success(next.toWireMap())
    }

    /** 相册选截图执行端侧离线 ML Kit OCR 并返回解析/匹配后的结构化草稿。 */
    private fun handleRecognizeImageFile(path: String, result: MethodChannel.Result) {
        if (path.isBlank()) {
            result.success(mapOf("ok" to false, "reason" to "empty_path", "message" to "图片路径为空"))
            return
        }
        MlKitOcrRecognizer.recognizeFilePath(
            context = appContext,
            path = path,
            onResult = { nodes ->
                val config = NativeAutoStore.getConfig(appContext)
                when (val outcome = PaymentPageParser.parse(nodes, channel = "ocr", recognizeBillDetail = config.recognizeBillDetail)) {
                    is ParseOutcome.Matched -> {
                        val snapshot = NativeAutoStore.getSnapshot(appContext)
                        val dedupRes = AutoBookkeepingPipeline.dedup.evaluate(outcome.candidate, snapshot.recentTransactions)
                        val effectiveDedup = if (dedupRes is CrossChannelDedup.DedupResult.Suppress) {
                            CrossChannelDedup.DedupResult.AllowWithWarning(dedupRes.detail)
                        } else {
                            dedupRes
                        }
                        val draft = NativeSmartMatcher.match(outcome.candidate, snapshot, config, effectiveDedup)
                        if (draft != null) {
                            AutoBookkeepingPipeline.recordDiagnostic(
                                appContext, "ocr", draft.sourceApp, "matched", "gallery_ocr",
                                "相册识图命中 ${draft.amount} / ${draft.merchant ?: draft.sourceAppLabel}",
                            )
                            mainHandler.post { result.success(mapOf("ok" to true, "draft" to draft.toWireMap())) }
                        } else {
                            mainHandler.post { result.success(mapOf("ok" to false, "reason" to "unmatched", "message" to "识别到金额但未命中规则")) }
                        }
                    }
                    is ParseOutcome.Skipped -> {
                        AutoBookkeepingPipeline.recordDiagnostic(
                            appContext, "ocr", "other", "skipped", outcome.reason, outcome.detail,
                        )
                        mainHandler.post { result.success(mapOf("ok" to false, "reason" to outcome.reason, "message" to outcome.detail)) }
                    }
                }
            },
            onError = { err ->
                AutoBookkeepingPipeline.recordDiagnostic(appContext, "ocr", "other", "error", "ocr_failed", err)
                mainHandler.post { result.success(mapOf("ok" to false, "reason" to "ocr_failed", "message" to err)) }
            },
        )
    }

    private fun queryPermissions(): Map<String, Boolean> = mapOf(
        "accessibilityEnabled" to isAccessibilityServiceEnabled(),
        "notificationListenerEnabled" to isNotificationListenerEnabled(),
        "overlayEnabled" to isOverlayPermissionGranted(),
        "notificationsEnabled" to isNotificationsEnabled(),
        "batteryOptimizedIgnored" to isIgnoringBatteryOptimizations(),
        "floatingBallRunning" to FloatingCaptureBallService.isRunning,
    )

    private fun isAccessibilityServiceEnabled(): Boolean {
        if (OneLedgerAccessibilityService.isConnected) return true
        val targetFull = OneLedgerAccessibilityService::class.java.name
        val targetSimple = OneLedgerAccessibilityService::class.java.simpleName
        val pkg = appContext.packageName
        val am = appContext.getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager
        val enabledList = try {
            am?.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK).orEmpty()
        } catch (_: Exception) {
            emptyList()
        }
        val matchedInManager = enabledList.any { info ->
            val si = info.resolveInfo?.serviceInfo
            val id = info.id.orEmpty()
            (si != null && si.packageName == pkg && (si.name == targetFull || si.name.endsWith(".$targetSimple") || si.name == targetSimple)) ||
                (id.contains(pkg) && id.contains(targetSimple))
        }
        if (matchedInManager) return true
        val services = Settings.Secure.getString(appContext.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
            ?: return false
        return services.split(":").any { entry ->
            val c = ComponentName.unflattenFromString(entry)
            (c != null && c.packageName == pkg && (c.className == targetFull || c.shortClassName.endsWith(".$targetSimple") || c.className.endsWith(".$targetSimple"))) ||
                (entry.contains(pkg) && entry.contains(targetSimple))
        }
    }

    private fun isNotificationListenerEnabled(): Boolean {
        if (OneLedgerNotificationService.isConnected) return true
        val pkg = appContext.packageName
        val byCompat = try {
            NotificationManagerCompat.getEnabledListenerPackages(appContext).contains(pkg)
        } catch (_: Exception) {
            false
        }
        if (byCompat) return true
        val listeners = Settings.Secure.getString(appContext.contentResolver, "enabled_notification_listeners")
            ?: return false
        val targetFull = OneLedgerNotificationService::class.java.name
        val targetSimple = OneLedgerNotificationService::class.java.simpleName
        return listeners.split(":").any { entry ->
            val c = ComponentName.unflattenFromString(entry)
            (c != null && c.packageName == pkg && (c.className == targetFull || c.shortClassName.endsWith(".$targetSimple") || c.className.endsWith(".$targetSimple"))) ||
                (entry.contains(pkg) && entry.contains(targetSimple))
        }
    }

    private fun isOverlayPermissionGranted(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) Settings.canDrawOverlays(appContext) else true

    private fun isNotificationsEnabled(): Boolean = try {
        NotificationManagerCompat.from(appContext).areNotificationsEnabled()
    } catch (_: Exception) {
        false
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = appContext.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return false
        return pm.isIgnoringBatteryOptimizations(appContext.packageName)
    }

    private fun openSettingsIntent(action: String) {
        val intent = Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            appContext.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            openAppDetailsFallback()
        }
    }

    private fun openOverlayPermissionSettings() {
        val intent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${appContext.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            appContext.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            openAppDetailsFallback()
        }
    }

    private fun openBatteryOptimizationSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                appContext.startActivity(intent)
                return
            } catch (_: ActivityNotFoundException) {
            }
        }
        openAppDetailsFallback()
    }

    private fun openAppNotificationSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, appContext.packageName)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${appContext.packageName}"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            appContext.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            openAppDetailsFallback()
        }
    }

    private fun openAppDetailsFallback() {
        val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${appContext.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            appContext.startActivity(fallback)
        } catch (_: Exception) {
        }
    }

    companion object {
        const val METHOD_CHANNEL_NAME = "com.oneledger/auto_bookkeeping"
        const val EVENT_CHANNEL_NAME = "com.oneledger/auto_bookkeeping/events"
    }
}
