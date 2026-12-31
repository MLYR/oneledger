package com.oneledger.oneledger_mobile

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.PowerManager
import android.os.Process
import android.view.Display
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import com.oneledger.oneledger_mobile.autobookkeeping.AccessibilityFallbackPolicy
import com.oneledger.oneledger_mobile.autobookkeeping.AutoBookkeepingPipeline
import com.oneledger.oneledger_mobile.autobookkeeping.AutoEventHub
import com.oneledger.oneledger_mobile.autobookkeeping.AutoTextSanitizer
import com.oneledger.oneledger_mobile.autobookkeeping.MlKitOcrRecognizer
import com.oneledger.oneledger_mobile.autobookkeeping.NativeAutoStore
import com.oneledger.oneledger_mobile.autobookkeeping.PageTextNode
import com.oneledger.oneledger_mobile.autobookkeeping.ParseOutcome
import com.oneledger.oneledger_mobile.autobookkeeping.PaymentPageParser
import java.lang.ref.WeakReference

/**
 * 无障碍动账采集服务（保持原包名与类名，确保覆盖安装不丢系统授权）。
 *
 * 针对微信 Android 14-16 `accessibilityDataSensitive="yes"` 与 XWeb/LiteApp 屏蔽做专项强化：
 * - 配置声明 `isAccessibilityTool="true"`、`canTakeScreenshot="true"`、`feedbackAllMask`；
 * - 多窗口聚合扫描 `rootInActiveWindow` + 同包名 `TYPE_APPLICATION` 窗口 + `event.source` 向上攀爬兜底；
 * - 防饥饿 150ms/380ms 防抖 + 微信/支付宝切换首探失败后 450ms 二次重探；
 * - 重探后仍为空节点/空根节点时，在 Android 11+ (API 30+) 自动调用静音 `takeScreenshot()` 转离线 OCR 解析。
 */
class OneLedgerAccessibilityService : AccessibilityService() {

    private val sourceLock = Any()
    private var pendingSourceRoot: AccessibilityNodeInfo? = null
    private var workerThread: HandlerThread? = null
    private var workerHandler: Handler? = null
    @Volatile
    private var lastSkipLogMs: Long = 0L
    @Volatile
    private var pendingWindowChange: Boolean = false
    @Volatile
    private var lastWindowChangeAtMs: Long = 0L
    @Volatile
    private var lastCheckoutOrSensitiveAtMs: Long = 0L
    private var lastScreenshotMs: Long = 0L
    private var firstEventInBurstMs: Long = 0L
    private var pendingRetryRunnable: Runnable? = null
    private var activeTaskRunnable: Runnable? = null

    @Volatile
    private var screenshotInFlight: Boolean = false

    override fun onCreate() {
        super.onCreate()
        NativeAutoStore.init(applicationContext)
        ensureWorkerThread()
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        NativeAutoStore.init(applicationContext)
        ensureWorkerThread()
        isConnected = true
        activeServiceRef = WeakReference(this)
        AutoEventHub.emit(
            mapOf(
                "kind" to "permission_changed",
                "channel" to "accessibility",
                "enabled" to true,
                "timestampMs" to System.currentTimeMillis(),
            ),
        )
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val type = event.eventType
        if (type != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            type != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) {
            return
        }
        val pkg = event.packageName?.toString() ?: return
        if (pkg == applicationContext.packageName) return
        if (pkg !in PaymentPageParser.SUPPORTED_PACKAGES) {
            if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
                cancelPendingProbes()
                AutoBookkeepingPipeline.dedup.notifyPackageChanged(pkg)
            }
            return
        }
        if (isDeviceLockedOrScreenOff() || QuickConfirmOverlayManager.isShowing) return
        if (!NativeAutoStore.getConfig(applicationContext).masterEnabled) return

        val isWindowChange = type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
        val now = System.currentTimeMillis()
        if (isWindowChange) {
            AutoBookkeepingPipeline.dedup.notifyPackageChanged(pkg)
            // 黏性保留窗口切换标记，避免随后的入场动画内容变化事件将其抹除。
            pendingWindowChange = true
            lastWindowChangeAtMs = now
        }
        captureClimbedSourceRoot(event, pkg)?.let { replacePendingSourceRoot(it) }

        val handler = ensureWorkerThread()
        if (firstEventInBurstMs == 0L) firstEventInBurstMs = now
        val elapsed = now - firstEventInBurstMs
        val delayMs = if (elapsed >= MAX_BURST_WAIT_MS) 0L else DEBOUNCE_MS

        activeTaskRunnable?.let { handler.removeCallbacks(it) }
        if (isWindowChange) {
            pendingRetryRunnable?.let { handler.removeCallbacks(it) }
            pendingRetryRunnable = null
        }

        val task = Runnable {
            firstEventInBurstMs = 0L
            val execNow = System.currentTimeMillis()
            val effectiveWindowChange =
                pendingWindowChange || (execNow - lastWindowChangeAtMs <= RECENT_WINDOW_CHANGE_MS)
            pendingWindowChange = false
            processCurrentWindows(
                expectedPkg = pkg,
                isWindowChange = effectiveWindowChange,
                allowRetry = effectiveWindowChange,
                fromWindowChange = effectiveWindowChange,
            )
        }
        activeTaskRunnable = task
        handler.postDelayed(task, delayMs)
    }

    /** 聚合目标包名全部窗口节点并解析；微信/支付宝窗口切换重探仍为空时走静音截屏 OCR 兜底。 */
    private fun processCurrentWindows(
        expectedPkg: String,
        isWindowChange: Boolean,
        allowRetry: Boolean,
        fromWindowChange: Boolean,
    ) {
        if (isDeviceLockedOrScreenOff() || QuickConfirmOverlayManager.isShowing) return
        val config = NativeAutoStore.getConfig(applicationContext)
        if (!config.masterEnabled) return

        val hasRecentCheckout =
            lastCheckoutOrSensitiveAtMs > 0L &&
                (System.currentTimeMillis() - lastCheckoutOrSensitiveAtMs <= RECENT_CHECKOUT_WINDOW_MS)

        val roots = resolveTargetRoots(expectedPkg)
        if (roots.isEmpty()) {
            logSkippedIfNeeded(expectedPkg, "empty_roots", "未获取到目标应用窗口根节点", isWindowChange, emptyList())
            if (allowRetry && AccessibilityFallbackPolicy.shouldRetryAfterSkip(expectedPkg, "empty_roots", fromWindowChange, hasRecentCheckout)) {
                scheduleFollowUpIfNeeded(expectedPkg, fromWindowChange || hasRecentCheckout)
            } else if (!allowRetry && AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(expectedPkg, "empty_roots", emptyList(), fromWindowChange, hasRecentCheckout)) {
                triggerScreenshotFallbackIfEligible(expectedPkg)
            }
            return
        }

        val nodes = mutableListOf<PageTextNode>()
        val seenKeys = HashSet<String>()
        val visitState = VisitBudget()
        try {
            for (root in roots) {
                collectVisibleNodes(root, nodes, seenKeys, depth = 0, insideWeb = false, budget = visitState)
                if (nodes.size >= MAX_TEXT_NODES || visitState.visited >= MAX_VISIT_NODES) break
            }
        } finally {
            for (root in roots) recycleSafely(root)
        }

        if (nodes.isEmpty()) {
            logSkippedIfNeeded(expectedPkg, "empty_nodes", "窗口已打开但未提取到可读节点", isWindowChange, nodes)
            if (allowRetry && AccessibilityFallbackPolicy.shouldRetryAfterSkip(expectedPkg, "empty_nodes", fromWindowChange, hasRecentCheckout)) {
                scheduleFollowUpIfNeeded(expectedPkg, fromWindowChange || hasRecentCheckout)
            } else if (!allowRetry && AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(expectedPkg, "empty_nodes", nodes, fromWindowChange, hasRecentCheckout)) {
                triggerScreenshotFallbackIfEligible(expectedPkg)
            }
            return
        }

        when (
            val outcome = PaymentPageParser.parse(
                nodes = nodes,
                channel = "accessibility",
                packageName = expectedPkg,
                recognizeBillDetail = config.recognizeBillDetail,
            )
        ) {
            is ParseOutcome.Matched -> {
                lastCheckoutOrSensitiveAtMs = 0L
                pendingRetryRunnable?.let { ensureWorkerThread().removeCallbacks(it) }
                pendingRetryRunnable = null
                AutoBookkeepingPipeline.handleParsedCandidate(
                    applicationContext,
                    outcome.candidate,
                    WeakReference(this),
                )
            }
            is ParseOutcome.Skipped -> {
                logSkippedIfNeeded(expectedPkg, outcome.reason, outcome.detail, isWindowChange, nodes)
                if (AccessibilityFallbackPolicy.isCorePaymentApp(expectedPkg) &&
                    (outcome.reason == "pending_checkout" || outcome.reason == "sensitive_page")
                ) {
                    // 记录刚经过结账/密码弹层，兼容同窗口无状态切换直跳支付结果页。
                    lastCheckoutOrSensitiveAtMs = System.currentTimeMillis()
                } else if (allowRetry && AccessibilityFallbackPolicy.shouldRetryAfterSkip(
                        expectedPkg = expectedPkg,
                        reason = outcome.reason,
                        allowRetry = fromWindowChange || hasRecentCheckout,
                        hasRecentCheckout = hasRecentCheckout,
                    )
                ) {
                    scheduleFollowUpIfNeeded(expectedPkg, fromWindowChange || hasRecentCheckout || outcome.reason == "no_amount")
                } else if (!allowRetry && AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                        expectedPkg = expectedPkg,
                        reason = outcome.reason,
                        nodes = nodes,
                        fromWindowChange = fromWindowChange,
                        hasRecentCheckout = hasRecentCheckout,
                    )
                ) {
                    triggerScreenshotFallbackIfEligible(expectedPkg)
                }
            }
        }
    }

    /** 微信/支付宝 XWeb 异步渲染场景：首次未命中后 450ms 补探一次。 */
    private fun scheduleFollowUpIfNeeded(expectedPkg: String, fromWindowChange: Boolean) {
        if (expectedPkg != "com.tencent.mm" && expectedPkg != "com.eg.android.AlipayGphone") return
        val handler = ensureWorkerThread()
        pendingRetryRunnable?.let { handler.removeCallbacks(it) }
        val retry = Runnable {
            pendingRetryRunnable = null
            processCurrentWindows(
                expectedPkg = expectedPkg,
                isWindowChange = false,
                allowRetry = false,
                fromWindowChange = fromWindowChange,
            )
        }
        pendingRetryRunnable = retry
        handler.postDelayed(retry, WEB_RETRY_DELAY_MS)
    }

    /**
     * 无障碍树重探仍为空时，在 Android 11+ (API 30+) 调用静音 `takeScreenshot()` 转离线 ML Kit OCR。
     * 仅针对微信/支付宝窗口切换触发，受 4s 冷却、锁屏、浮卡展示态与总开关保护。
     */
    private fun triggerScreenshotFallbackIfEligible(expectedPkg: String) {
        if (expectedPkg != "com.tencent.mm" && expectedPkg != "com.eg.android.AlipayGphone") return
        val sourceApp = PaymentPageParser.SUPPORTED_PACKAGES[expectedPkg] ?: "other"
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            logSkippedIfNeeded(expectedPkg, "acc_ocr_fallback_skipped", "系统版本低于 Android 11，跳过静音截屏", true, emptyList())
            return
        }
        if (isDeviceLockedOrScreenOff() || QuickConfirmOverlayManager.isShowing) return
        if (!NativeAutoStore.getConfig(applicationContext).masterEnabled) return

        val now = System.currentTimeMillis()
        if (screenshotInFlight || now - lastScreenshotMs < SCREENSHOT_COOLDOWN_MS) {
            return
        }
        screenshotInFlight = true
        lastScreenshotMs = now
        lastCheckoutOrSensitiveAtMs = 0L
        try {
            takeScreenshot(
                Display.DEFAULT_DISPLAY,
                mainExecutor,
                object : TakeScreenshotCallback {
                    override fun onSuccess(screenshot: ScreenshotResult) {
                        val handler = workerHandler
                        val posted = handler != null && handler.post {
                            handleScreenshotResult(expectedPkg, sourceApp, screenshot)
                        }
                        if (!posted) {
                            try {
                                screenshot.hardwareBuffer.close()
                            } catch (_: Exception) {
                            }
                            screenshotInFlight = false
                        }
                    }

                    override fun onFailure(errorCode: Int) {
                        screenshotInFlight = false
                        AutoBookkeepingPipeline.recordDiagnostic(
                            applicationContext,
                            "accessibility",
                            sourceApp,
                            "skipped",
                            "acc_screenshot_failed",
                            "静音截屏兜底失败 (code=$errorCode)",
                        )
                    }
                },
            )
        } catch (t: Throwable) {
            screenshotInFlight = false
            AutoBookkeepingPipeline.recordDiagnostic(
                applicationContext,
                "accessibility",
                sourceApp,
                "skipped",
                "acc_screenshot_failed",
                "触发静音截屏异常: ${t.message ?: t.javaClass.simpleName}",
            )
        }
    }

    private fun handleScreenshotResult(expectedPkg: String, sourceApp: String, screenshot: ScreenshotResult) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            screenshotInFlight = false
            return
        }
        val softBitmap = try {
            val hardwareBuffer = screenshot.hardwareBuffer
            try {
                val wrapped = Bitmap.wrapHardwareBuffer(hardwareBuffer, screenshot.colorSpace)
                if (wrapped == null) {
                    null
                } else {
                    try {
                        wrapped.copy(Bitmap.Config.ARGB_8888, false)
                    } finally {
                        wrapped.recycle()
                    }
                }
            } finally {
                try {
                    hardwareBuffer.close()
                } catch (_: Exception) {
                }
            }
        } catch (t: Throwable) {
            screenshotInFlight = false
            AutoBookkeepingPipeline.recordDiagnostic(
                applicationContext,
                "accessibility",
                sourceApp,
                "skipped",
                "acc_ocr_fallback_skipped",
                "转换截屏帧失败: ${t.message ?: t.javaClass.simpleName}",
            )
            return
        }

        if (softBitmap == null) {
            screenshotInFlight = false
            AutoBookkeepingPipeline.recordDiagnostic(
                applicationContext,
                "accessibility",
                sourceApp,
                "skipped",
                "acc_ocr_fallback_skipped",
                "硬件帧转换软件位图为空",
            )
            return
        }

        if (isDeviceLockedOrScreenOff() || QuickConfirmOverlayManager.isShowing ||
            !NativeAutoStore.getConfig(applicationContext).masterEnabled
        ) {
            softBitmap.recycle()
            screenshotInFlight = false
            return
        }

        MlKitOcrRecognizer.recognizeBitmap(
            context = applicationContext,
            bitmap = softBitmap,
            onResult = { nodes ->
                if (!softBitmap.isRecycled) softBitmap.recycle()
                screenshotInFlight = false
                val cfg = NativeAutoStore.getConfig(applicationContext)
                if (!cfg.masterEnabled || QuickConfirmOverlayManager.isShowing) return@recognizeBitmap
                when (
                    val outcome = PaymentPageParser.parse(
                        nodes = nodes,
                        channel = "ocr",
                        packageName = expectedPkg,
                        recognizeBillDetail = cfg.recognizeBillDetail,
                    )
                ) {
                    is ParseOutcome.Matched -> {
                        AutoBookkeepingPipeline.handleParsedCandidate(
                            applicationContext,
                            outcome.candidate,
                            WeakReference(this),
                        )
                    }
                    is ParseOutcome.Skipped -> {
                        logSkippedIfNeeded(expectedPkg, "acc_ocr_${outcome.reason}", "静音截屏OCR: ${outcome.detail}", true, nodes)
                    }
                }
            },
            onError = { err ->
                if (!softBitmap.isRecycled) softBitmap.recycle()
                screenshotInFlight = false
                AutoBookkeepingPipeline.recordDiagnostic(
                    applicationContext,
                    "ocr",
                    sourceApp,
                    "error",
                    "ocr_failed",
                    err,
                )
            },
        )
    }

    private fun logSkippedIfNeeded(
        expectedPkg: String,
        reason: String,
        detail: String,
        isWindowChange: Boolean,
        nodes: List<PageTextNode>,
    ) {
        val now = System.currentTimeMillis()
        if (now - lastSkipLogMs < SKIP_LOG_THROTTLE_MS) return
        val normalizedReason = reason.removePrefix("acc_ocr_")
        val isCoreApp = expectedPkg == "com.tencent.mm" || expectedPkg == "com.eg.android.AlipayGphone"
        val joined = if (nodes.isNotEmpty()) nodes.joinToString(" ") { it.text } else ""
        val hasBillHint = joined.contains("¥") || joined.contains("￥") ||
            joined.contains("支付") || joined.contains("转账") || joined.contains("当前状态") ||
            joined.contains("收钱") || joined.contains("红包") || joined.contains("退款")
        val shouldLog = normalizedReason !in setOf("empty_nodes", "empty_roots", "not_bill_page") ||
            (isCoreApp && (isWindowChange || hasBillHint))
        if (!shouldLog) return

        lastSkipLogMs = now
        val preview = if (joined.isNotBlank()) " preview=${AutoTextSanitizer.sanitizeSnippet(joined, maxLen = 45)}" else ""
        AutoBookkeepingPipeline.recordDiagnostic(
            applicationContext,
            "accessibility",
            PaymentPageParser.SUPPORTED_PACKAGES[expectedPkg] ?: "other",
            "skipped",
            reason,
            "$detail (nodes=${nodes.size}$preview)",
        )
    }

    /** 聚合 `rootInActiveWindow`、全部同包名窗口与 `event.source` 攀爬根节点，防止单窗口空节点。 */
    private fun resolveTargetRoots(expectedPkg: String): List<AccessibilityNodeInfo> {
        val results = mutableListOf<AccessibilityNodeInfo>()
        val seenIds = HashSet<Int>()

        val active = try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        }
        if (active != null) {
            if (active.packageName?.toString() == expectedPkg) {
                results.add(active)
                seenIds.add(active.windowId)
            } else {
                recycleSafely(active)
            }
        }

        val windowList = try {
            windows.orEmpty()
        } catch (_: Exception) {
            emptyList()
        }
        for (win in windowList) {
            if (win == null || win.type != AccessibilityWindowInfo.TYPE_APPLICATION) continue
            if (win.id in seenIds) continue
            val root = try {
                win.root
            } catch (_: Exception) {
                null
            } ?: continue
            if (root.packageName?.toString() == expectedPkg) {
                results.add(root)
                seenIds.add(win.id)
            } else {
                recycleSafely(root)
            }
        }

        val fallback = consumePendingSourceRoot()
        if (fallback != null) {
            if (results.isEmpty() && fallback.packageName?.toString() == expectedPkg) {
                results.add(fallback)
            } else {
                recycleSafely(fallback)
            }
        }
        return results
    }

    /** 从事件源节点向上攀爬至同包名最顶层父节点，作为窗口 API 返回空时的兜底根节点。 */
    private fun captureClimbedSourceRoot(event: AccessibilityEvent, expectedPkg: String): AccessibilityNodeInfo? {
        var current = try {
            event.source
        } catch (_: Exception) {
            null
        } ?: return null
        if (current.packageName?.toString() != expectedPkg) {
            recycleSafely(current)
            return null
        }
        var hops = 0
        while (hops < MAX_PARENT_CLIMB) {
            val parent = try {
                current.parent
            } catch (_: Exception) {
                null
            } ?: break
            if (parent.packageName?.toString() != expectedPkg) {
                recycleSafely(parent)
                break
            }
            recycleSafely(current)
            current = parent
            hops += 1
        }
        return current
    }

    private fun replacePendingSourceRoot(next: AccessibilityNodeInfo) {
        synchronized(sourceLock) {
            pendingSourceRoot?.let { recycleSafely(it) }
            pendingSourceRoot = next
        }
    }

    private fun consumePendingSourceRoot(): AccessibilityNodeInfo? =
        synchronized(sourceLock) {
            val current = pendingSourceRoot
            pendingSourceRoot = null
            current
        }

    private fun clearPendingSourceRoot() {
        synchronized(sourceLock) {
            pendingSourceRoot?.let { recycleSafely(it) }
            pendingSourceRoot = null
        }
    }

    /** 受容器遍历上限、深度上限与可见性约束的 DFS 采集（兼容 WebView 零框虚拟节点）。 */
    private fun collectVisibleNodes(
        node: AccessibilityNodeInfo,
        out: MutableList<PageTextNode>,
        seenKeys: MutableSet<String>,
        depth: Int,
        insideWeb: Boolean,
        budget: VisitBudget,
    ) {
        if (depth > MAX_DEPTH || out.size >= MAX_TEXT_NODES || budget.visited >= MAX_VISIT_NODES) return
        budget.visited += 1

        val clsName = node.className?.toString().orEmpty()
        val isWebNode = insideWeb || clsName.contains("WebView", ignoreCase = true) ||
            clsName.contains("XWeb", ignoreCase = true) || clsName.contains("LiteApp", ignoreCase = true)
        val rect = Rect()
        node.getBoundsInScreen(rect)
        val hasBounds = rect.width() > 0 && rect.height() > 0 && rect.right > 0 && rect.bottom > 0
        val isUserVisible = try {
            node.isVisibleToUser
        } catch (_: Exception) {
            true
        }

        val text = node.text?.toString()?.trim()
        val desc = node.contentDescription?.toString()?.trim()
        if ((!text.isNullOrEmpty() || !desc.isNullOrEmpty()) && (hasBounds || (isWebNode && isUserVisible))) {
            val viewId = node.viewIdResourceName
            val nodeLeft = if (hasBounds) rect.left else 0
            val nodeTop = if (hasBounds) rect.top else budget.nextSyntheticY()
            val nodeRight = if (hasBounds) rect.right else 420
            val nodeBottom = if (hasBounds) rect.bottom else nodeTop + 42

            if (!text.isNullOrEmpty()) {
                val key = "$text|$nodeLeft|$nodeTop"
                if (seenKeys.add(key)) {
                    out.add(PageTextNode(text, nodeLeft, nodeTop, nodeRight, nodeBottom, viewId, clsName.ifEmpty { null }))
                }
            }
            if (!desc.isNullOrEmpty() && desc != text) {
                val key = "$desc|$nodeLeft|$nodeTop"
                if (seenKeys.add(key)) {
                    out.add(PageTextNode(desc, nodeLeft, nodeTop, nodeRight, nodeBottom, viewId, clsName.ifEmpty { null }))
                }
            }
        }

        val count = node.childCount
        for (i in 0 until count) {
            if (out.size >= MAX_TEXT_NODES || budget.visited >= MAX_VISIT_NODES) break
            val child = node.getChild(i) ?: continue
            try {
                collectVisibleNodes(child, out, seenKeys, depth + 1, isWebNode, budget)
            } finally {
                recycleSafely(child)
            }
        }
    }

    private fun isDeviceLockedOrScreenOff(): Boolean {
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        if (pm != null && !pm.isInteractive) return true
        val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        return km?.isKeyguardLocked == true
    }

    private fun cancelPendingProbes() {
        val handler = workerHandler
        if (handler != null) {
            activeTaskRunnable?.let { handler.removeCallbacks(it) }
            pendingRetryRunnable?.let { handler.removeCallbacks(it) }
        }
        activeTaskRunnable = null
        pendingRetryRunnable = null
        firstEventInBurstMs = 0L
        pendingWindowChange = false
        lastWindowChangeAtMs = 0L
        lastCheckoutOrSensitiveAtMs = 0L
        clearPendingSourceRoot()
    }

    private fun ensureWorkerThread(): Handler {
        workerHandler?.let { return it }
        val thread = HandlerThread("OneLedger-AutoAcc", Process.THREAD_PRIORITY_BACKGROUND).apply { start() }
        val handler = Handler(thread.looper)
        workerThread = thread
        workerHandler = handler
        return handler
    }

    override fun onUnbind(intent: Intent?): Boolean {
        isConnected = false
        activeServiceRef = null
        cancelPendingProbes()
        AutoEventHub.emit(
            mapOf(
                "kind" to "permission_changed",
                "channel" to "accessibility",
                "enabled" to false,
                "timestampMs" to System.currentTimeMillis(),
            ),
        )
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        isConnected = false
        activeServiceRef = null
        cancelPendingProbes()
        workerThread?.quitSafely()
        workerThread = null
        workerHandler = null
        super.onDestroy()
    }

    override fun onInterrupt() {
        // 无需额外中断状态。
    }

    @Suppress("DEPRECATION")
    private fun recycleSafely(node: AccessibilityNodeInfo) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            try {
                node.recycle()
            } catch (_: IllegalStateException) {
            }
        }
    }

    private class VisitBudget {
        var visited: Int = 0
        private var syntheticY: Int = 200
        fun nextSyntheticY(): Int {
            val y = syntheticY
            syntheticY += 56
            return y
        }
    }

    companion object {
        @Volatile
        var isConnected: Boolean = false

        @Volatile
        var activeServiceRef: WeakReference<AccessibilityService>? = null

        private const val DEBOUNCE_MS = 150L
        private const val MAX_BURST_WAIT_MS = 380L
        private const val WEB_RETRY_DELAY_MS = 450L
        private const val RECENT_WINDOW_CHANGE_MS = 2_500L
        private const val RECENT_CHECKOUT_WINDOW_MS = 8_000L
        private const val SCREENSHOT_COOLDOWN_MS = 4_000L
        private const val SKIP_LOG_THROTTLE_MS = 2_500L
        private const val MAX_VISIT_NODES = 4500
        private const val MAX_TEXT_NODES = 600
        private const val MAX_DEPTH = 60
        private const val MAX_PARENT_CLIMB = 20
    }
}
