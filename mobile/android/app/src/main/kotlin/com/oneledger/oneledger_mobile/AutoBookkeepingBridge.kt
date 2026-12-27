package com.oneledger.oneledger_mobile

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.ArrayDeque

/**
 * 本地文本清洗与动账字段提取工具（不打印任何明文敏感信息）。
 */
internal object AutoTextSanitizer {
    private val sensitiveMarkers = listOf(
        "验证码",
        "动态码",
        "校验码",
        "安全码",
        "登录密码",
        "支付密码",
        "交易密码",
        "CVV",
        "CVC",
        "口令",
    )

    private val incomeMarkers = listOf(
        "收款",
        "到账",
        "入账",
        "退款",
        "转入",
        "返现",
        "收益",
        "收入",
    )

    private val expenseMarkers = listOf(
        "付款",
        "支付",
        "扣款",
        "消费",
        "支出",
        "转出",
        "实付",
        "下单",
    )

    private val longDigitsRegex = Regex("\\d{10,}")
    private val anchoredAmountRegex = Regex(
        "(?:¥|￥|RMB|CNY|人民币|金额|实付|支付|付款|扣款|消费|收款|到账|入账|退款)\\s*[:：]?\\s*([0-9]{1,9}(?:,[0-9]{3})*(?:\\.[0-9]{1,2})?)",
        RegexOption.IGNORE_CASE,
    )
    private val yuanAmountRegex = Regex("([0-9]{1,9}(?:,[0-9]{3})*(?:\\.[0-9]{1,2})?)\\s*元")
    private val decimalAmountRegex = Regex("([0-9]{1,9}(?:,[0-9]{3})*\\.[0-9]{2})")
    private val merchantPatterns = listOf(
        Regex("向([^\\s，,。；;：:]{1,24}?)(?:付款|支付|转账)"),
        Regex("在([^\\s，,。；;：:]{1,24}?)(?:消费|支付|下单)"),
        Regex("(?:商户|收款方|交易对象)\\s*[:：]\\s*([^\\n，,。；;]{1,24})"),
    )

    fun containsSensitiveMarker(text: String): Boolean {
        val upper = text.uppercase()
        return sensitiveMarkers.any { upper.contains(it.uppercase()) }
    }

    fun sanitizeSnippet(raw: String, maxLen: Int = 220): String {
        val collapsed = raw.replace(Regex("\\s+"), " ").trim()
        val masked = collapsed.replace(longDigitsRegex, "****")
        return if (masked.length > maxLen) masked.substring(0, maxLen) else masked
    }

    fun extractAmount(text: String): String? {
        val candidates = listOf(anchoredAmountRegex, yuanAmountRegex, decimalAmountRegex)
        for (regex in candidates) {
            val match = regex.find(text) ?: continue
            val numeric = match.groupValues.getOrNull(1)?.replace(",", "") ?: continue
            if (isPositiveAmount(numeric)) {
                return numeric
            }
        }
        return null
    }

    private val directionNoisePhrases = listOf(
        "微信支付收款助手",
        "微信支付",
        "支付宝",
        "收款方",
        "付款方",
        "收款码",
        "付款码",
    )

    fun detectDirection(text: String): String {
        var cleaned = text
        for (phrase in directionNoisePhrases) {
            cleaned = cleaned.replace(phrase, "")
        }
        val hasIncome = incomeMarkers.any { cleaned.contains(it) }
        val hasExpense = expenseMarkers.any { cleaned.contains(it) }
        return if (hasIncome && !hasExpense) "income" else "expense"
    }

    fun extractMerchant(text: String): String? {
        for (pattern in merchantPatterns) {
            val value = pattern.find(text)?.groupValues?.getOrNull(1)?.trim()
            if (!value.isNullOrEmpty() && !containsSensitiveMarker(value)) {
                return sanitizeSnippet(value, maxLen = 40)
            }
        }
        return null
    }

    private fun isPositiveAmount(numeric: String): Boolean {
        val parts = numeric.split(".")
        if (parts.size > 2) return false
        val intPart = parts[0].trimStart('0')
        val fracPart = if (parts.size == 2) parts[1].trimEnd('0') else ""
        return intPart.isNotEmpty() || fracPart.isNotEmpty()
    }
}

/**
 * 原生采集服务与 Flutter EventChannel 之间的线程安全事件总线。
 */
internal object AutoEventHub {
    private const val MAX_PENDING_EVENTS = 50
    private const val DEDUP_WINDOW_MS = 2_000L

    private val lock = Any()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val pendingEvents = ArrayDeque<Map<String, Any?>>()
    private var eventSink: EventChannel.EventSink? = null
    private var lastSignature: String? = null
    private var lastEmitElapsedMs: Long = 0L

    fun attachSink(sink: EventChannel.EventSink?) {
        synchronized(lock) {
            eventSink = sink
        }
    }

    fun shouldEmit(signature: String): Boolean {
        val now = SystemClock.elapsedRealtime()
        synchronized(lock) {
            if (signature == lastSignature && now - lastEmitElapsedMs < DEDUP_WINDOW_MS) {
                return false
            }
            lastSignature = signature
            lastEmitElapsedMs = now
            return true
        }
    }

    fun emit(event: Map<String, Any?>) {
        val activeSink = synchronized(lock) {
            val sink = eventSink
            if (sink == null) {
                if (pendingEvents.size >= MAX_PENDING_EVENTS) {
                    pendingEvents.removeFirst()
                }
                pendingEvents.addLast(event)
            }
            sink
        }
        if (activeSink != null) {
            mainHandler.post {
                val currentSink = synchronized(lock) { eventSink }
                currentSink?.success(event)
            }
        }
    }

    fun peekPendingEvents(): List<Map<String, Any?>> {
        synchronized(lock) {
            return pendingEvents.toList()
        }
    }

    fun clearPendingEvents() {
        synchronized(lock) {
            pendingEvents.clear()
        }
    }
}

/**
 * 自动记账 MethodChannel / EventChannel 原生桥接。
 */
class AutoBookkeepingBridge(
    context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val appContext = context.applicationContext
    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME)
    private val overlayManager = QuickConfirmOverlayManager(appContext)

    init {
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
            "showQuickConfirmOverlay" -> {
                val args = call.arguments as? Map<*, *>
                val shown = if (args != null) overlayManager.show(args) else false
                result.success(shown)
            }
            "hideQuickConfirmOverlay" -> {
                overlayManager.hide()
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

    fun dispose() {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        AutoEventHub.attachSink(null)
        overlayManager.hide()
    }

    private fun queryPermissions(): Map<String, Boolean> {
        return mapOf(
            "accessibilityEnabled" to isAccessibilityServiceEnabled(),
            "notificationListenerEnabled" to isNotificationListenerEnabled(),
            "overlayEnabled" to isOverlayPermissionGranted(),
        )
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        val enabled = try {
            Settings.Secure.getInt(
                appContext.contentResolver,
                Settings.Secure.ACCESSIBILITY_ENABLED,
                0,
            )
        } catch (_: Exception) {
            0
        }
        if (enabled != 1) return false
        val services = Settings.Secure.getString(
            appContext.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: return false
        val targetClass = OneLedgerAccessibilityService::class.java.name
        return services.split(":").any { entry ->
            val component = ComponentName.unflattenFromString(entry)
            component != null &&
                component.packageName == appContext.packageName &&
                component.className == targetClass
        }
    }

    private fun isNotificationListenerEnabled(): Boolean {
        val listeners = Settings.Secure.getString(
            appContext.contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        val targetClass = OneLedgerNotificationService::class.java.name
        return listeners.split(":").any { entry ->
            val component = ComponentName.unflattenFromString(entry)
            component != null &&
                component.packageName == appContext.packageName &&
                component.className == targetClass
        }
    }

    private fun isOverlayPermissionGranted(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(appContext)
        } else {
            true
        }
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
        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:${appContext.packageName}"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            appContext.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            openAppDetailsFallback()
        }
    }

    private fun openAppDetailsFallback() {
        val fallback = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:${appContext.packageName}"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            appContext.startActivity(fallback)
        } catch (_: Exception) {
            // 忽略无法跳转设置页的定制 ROM 异常。
        }
    }

    companion object {
        const val METHOD_CHANNEL_NAME = "com.oneledger/auto_bookkeeping"
        const val EVENT_CHANNEL_NAME = "com.oneledger/auto_bookkeeping/events"
    }
}
