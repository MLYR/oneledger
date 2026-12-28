package com.oneledger.oneledger_mobile

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.os.Build
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import java.util.UUID

/**
 * 无障碍动账采集服务：仅监听微信与支付宝的支付结果页窗口变化。
 *
 * 通过节点数量、深度与总文本长度三道上限避免遍历大树卡顿，丢弃含敏感词页面，
 * 并基于 `acc|pkg|direction|amount` 签名执行 2 秒去重后推入 [AutoEventHub]。
 */
class OneLedgerAccessibilityService : AccessibilityService() {

    /** 过滤窗口状态/内容变化与包名白名单，提取金额、收支方向及脱敏摘要后发送 capture 事件。 */
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val type = event.eventType
        if (type != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            type != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) {
            return
        }
        val pkg = event.packageName?.toString() ?: return
        val sourceApp = SUPPORTED_PACKAGES[pkg] ?: return

        val root = rootInActiveWindow ?: return
        val collected = StringBuilder()
        var visited = 0
        try {
            collectNodeTexts(root, collected, depth = 0) {
                visited += 1
                visited <= MAX_NODES
            }
        } finally {
            recycleSafely(root)
        }

        val combinedText = collected.toString().trim()
        if (combinedText.isEmpty()) return
        if (AutoTextSanitizer.containsSensitiveMarker(combinedText)) return
        if (PAYMENT_KEYWORDS.none { combinedText.contains(it) }) return

        val amountHint = AutoTextSanitizer.extractAmount(combinedText) ?: return
        val direction = AutoTextSanitizer.detectDirection(combinedText)
        val signature = "acc|$pkg|$direction|$amountHint"
        if (!AutoEventHub.shouldEmit(signature)) return

        val merchantHint = AutoTextSanitizer.extractMerchant(combinedText)
        val sanitized = AutoTextSanitizer.sanitizeSnippet(combinedText)
        val title = if (sourceApp == "wechat") "微信支付结果" else "支付宝动账页面"

        AutoEventHub.emit(
            mapOf(
                "id" to UUID.randomUUID().toString(),
                "kind" to "capture",
                "channel" to "accessibility",
                "sourceApp" to sourceApp,
                "packageName" to pkg,
                "title" to title,
                "rawText" to sanitized,
                "amountHint" to amountHint,
                "merchantHint" to merchantHint,
                "txTypeHint" to direction,
                "timestampMs" to System.currentTimeMillis(),
            ),
        )
    }

    /** 服务成功绑定后置位在线状态并主动通知 Flutter 刷新权限展示。 */
    override fun onServiceConnected() {
        super.onServiceConnected()
        isConnected = true
        AutoEventHub.emit(
            mapOf(
                "kind" to "permission_changed",
                "channel" to "accessibility",
                "enabled" to true,
                "timestampMs" to System.currentTimeMillis(),
            ),
        )
    }

    /** 服务解绑时清除在线标志并推送权限变更事件。 */
    override fun onUnbind(intent: Intent?): Boolean {
        isConnected = false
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

    /** 服务销毁时确保在线状态复位。 */
    override fun onDestroy() {
        isConnected = false
        super.onDestroy()
    }

    override fun onInterrupt() {
        // 无需额外中断状态。
    }

    /** 受节点数、深度与长度限制的 DFS 文本采集，遍历后及时回收子节点引用。 */
    private fun collectNodeTexts(
        node: AccessibilityNodeInfo,
        out: StringBuilder,
        depth: Int,
        canVisitNext: () -> Boolean,
    ) {
        if (depth > MAX_DEPTH || out.length >= MAX_TEXT_LENGTH || !canVisitNext()) {
            return
        }
        val text = node.text?.toString()?.trim()
        if (!text.isNullOrEmpty()) {
            if (out.isNotEmpty()) out.append(' ')
            out.append(text)
        }
        val desc = node.contentDescription?.toString()?.trim()
        if (!desc.isNullOrEmpty() && desc != text) {
            if (out.isNotEmpty()) out.append(' ')
            out.append(desc)
        }
        val count = node.childCount
        for (i in 0 until count) {
            val child = node.getChild(i) ?: continue
            try {
                collectNodeTexts(child, out, depth + 1, canVisitNext)
            } finally {
                recycleSafely(child)
            }
            if (out.length >= MAX_TEXT_LENGTH) break
        }
    }

    /** Android 14 起系统不再要求手动回收无障碍节点，仅在旧版本调用 `recycle()`。 */
    @Suppress("DEPRECATION")
    private fun recycleSafely(node: AccessibilityNodeInfo) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            try {
                node.recycle()
            } catch (_: IllegalStateException) {
                // 节点可能已被系统回收。
            }
        }
    }

    companion object {
        // 实时绑定状态：用于规避部分国产 ROM 异步回写 Settings.Secure 造成的误判。
        @Volatile
        var isConnected: Boolean = false

        private const val MAX_NODES = 160
        private const val MAX_DEPTH = 14
        private const val MAX_TEXT_LENGTH = 900

        private val SUPPORTED_PACKAGES = mapOf(
            "com.tencent.mm" to "wechat",
            "com.eg.android.AlipayGphone" to "alipay",
        )

        private val PAYMENT_KEYWORDS = listOf(
            "支付成功",
            "付款成功",
            "已支付",
            "收款成功",
            "向商家付款",
            "转账成功",
            "交易成功",
            "扣款成功",
            "实付",
        )
    }
}
