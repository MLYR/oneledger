package com.oneledger.oneledger_mobile

import android.accessibilityservice.AccessibilityService
import android.os.Build
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import java.util.UUID

/**
 * 监听微信与支付宝支付结果页面文本并提取本地动账事件（2 秒防抖去重）。
 */
class OneLedgerAccessibilityService : AccessibilityService() {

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

    override fun onInterrupt() {
        // 无需额外中断状态。
    }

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
