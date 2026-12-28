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
import android.os.SystemClock
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import androidx.core.app.NotificationManagerCompat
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

    /** 检查是否命中验证码/密码/安全码等敏感关键词，命中后整条采集事件直接丢弃。 */
    fun containsSensitiveMarker(text: String): Boolean {
        val upper = text.uppercase()
        return sensitiveMarkers.any { upper.contains(it.uppercase()) }
    }

    /** 压缩空白字符并将 10 位及以上连续数字（卡号/订单号等）脱敏为 `****`。 */
    fun sanitizeSnippet(raw: String, maxLen: Int = 220): String {
        val collapsed = raw.replace(Regex("\\s+"), " ").trim()
        val masked = collapsed.replace(longDigitsRegex, "****")
        return if (masked.length > maxLen) masked.substring(0, maxLen) else masked
    }

    /** 按「带锚点词金额 → 元单位 → 两位小数」优先级提取首个正数金额。 */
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

    // 方向判定前剔除渠道与固定角色词，防止「微信支付」误判为支出或「收款方」误判为收入。
    private val directionNoisePhrases = listOf(
        "微信支付收款助手",
        "微信支付",
        "支付宝",
        "收款方",
        "付款方",
        "收款码",
        "付款码",
    )

    /** 判定交易收支方向；同时命中收支词或无明确信号时保守归类为 `expense`。 */
    fun detectDirection(text: String): String {
        var cleaned = text
        for (phrase in directionNoisePhrases) {
            cleaned = cleaned.replace(phrase, "")
        }
        val hasIncome = incomeMarkers.any { cleaned.contains(it) }
        val hasExpense = expenseMarkers.any { cleaned.contains(it) }
        return if (hasIncome && !hasExpense) "income" else "expense"
    }

    /** 基于常见动账句式提取商户名，若商户片段含敏感词则拒绝返回。 */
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
 *
 * Flutter 尚未订阅时最多缓存最近 50 条待处理事件；同时提供 2 秒内相同签名的防抖去重，
 * 避免同一笔支付的无障碍窗口变化与通知推送重复触发。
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

    /** 基于单调时钟 `elapsedRealtime` 执行 2 秒滑动窗口去重，防止系统校时影响防抖。 */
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

    /** 投递事件到主线程 EventSink；无活跃订阅时写入有界缓冲队列（超出丢弃最旧一条）。 */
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
 * 自动记账跨端桥接器（MethodChannel + EventChannel）。
 *
 * - MethodChannel `com.oneledger/auto_bookkeeping`：查询无障碍/通知监听/悬浮窗权限、
 *   跳转对应系统设置页、控显 1 秒确认悬浮条及读写待处理事件缓冲。
 * - EventChannel `com.oneledger/auto_bookkeeping/events`：实时推送动账采集与悬浮条按钮回调。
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

    /** 汇总三项系统授权开关，仅读取 Settings 安全表，不主动申请运行时弹窗权限。 */
    private fun queryPermissions(): Map<String, Boolean> {
        return mapOf(
            "accessibilityEnabled" to isAccessibilityServiceEnabled(),
            "notificationListenerEnabled" to isNotificationListenerEnabled(),
            "overlayEnabled" to isOverlayPermissionGranted(),
        )
    }

    /** 三重权威校验无障碍权限（实时连接标志 / AccessibilityManager / Settings 容错）。 */
    private fun isAccessibilityServiceEnabled(): Boolean {
        if (OneLedgerAccessibilityService.isConnected) return true

        val targetFull = OneLedgerAccessibilityService::class.java.name
        val targetSimple = OneLedgerAccessibilityService::class.java.simpleName
        val pkg = appContext.packageName

        val am = appContext.getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager
        val enabledList = try {
            am?.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
                .orEmpty()
        } catch (_: Exception) {
            emptyList()
        }
        val matchedInManager = enabledList.any { info ->
            val si = info.resolveInfo?.serviceInfo
            val id = info.id.orEmpty()
            (si != null &&
                si.packageName == pkg &&
                (si.name == targetFull ||
                    si.name.endsWith(".$targetSimple") ||
                    si.name == targetSimple)) ||
                (id.contains(pkg) && id.contains(targetSimple))
        }
        if (matchedInManager) return true

        // 兜底检查 Settings.Secure，不因 ACCESSIBILITY_ENABLED != 1 提前返回 false 兼容定制 ROM。
        val services = Settings.Secure.getString(
            appContext.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: return false
        return services.split(":").any { entry ->
            val component = ComponentName.unflattenFromString(entry)
            (component != null &&
                component.packageName == pkg &&
                (component.className == targetFull ||
                    component.shortClassName.endsWith(".$targetSimple") ||
                    component.className.endsWith(".$targetSimple"))) ||
                (entry.contains(pkg) && entry.contains(targetSimple))
        }
    }

    /** 三重校验通知监听权限（实时连接标志 / NotificationManagerCompat / Settings 容错）。 */
    private fun isNotificationListenerEnabled(): Boolean {
        if (OneLedgerNotificationService.isConnected) return true

        val pkg = appContext.packageName
        val enabledByCompat = try {
            NotificationManagerCompat.getEnabledListenerPackages(appContext).contains(pkg)
        } catch (_: Exception) {
            false
        }
        if (enabledByCompat) return true

        val listeners = Settings.Secure.getString(
            appContext.contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        val targetFull = OneLedgerNotificationService::class.java.name
        val targetSimple = OneLedgerNotificationService::class.java.simpleName
        return listeners.split(":").any { entry ->
            val component = ComponentName.unflattenFromString(entry)
            (component != null &&
                component.packageName == pkg &&
                (component.className == targetFull ||
                    component.shortClassName.endsWith(".$targetSimple") ||
                    component.className.endsWith(".$targetSimple"))) ||
                (entry.contains(pkg) && entry.contains(targetSimple))
        }
    }

    /** Android 6.0+ 检查悬浮窗绘制授权；更低版本默认视为已授予。 */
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
