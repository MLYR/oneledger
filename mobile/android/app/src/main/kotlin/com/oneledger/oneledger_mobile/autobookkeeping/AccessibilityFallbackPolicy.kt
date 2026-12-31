package com.oneledger.oneledger_mobile.autobookkeeping

/**
 * 无障碍首探未命中时的重探与静音截屏 OCR 兜底决策策略（纯 Kotlin，无 Android 依赖）。
 *
 * 严格约束：
 * 1. 仅对微信/支付宝两个核心支付应用开启重探与静音截屏兜底；
 * 2. 硬敏感验证页（密码/验证码/CVV）与待付款结账页一律拦截，绝不发起截屏；
 * 3. 普通聊天页（节点数 > 6 且无明确 `no_amount` 完成态）不触发静音截屏。
 */
object AccessibilityFallbackPolicy {

    private val corePaymentPackages = setOf(
        "com.tencent.mm",
        "com.eg.android.AlipayGphone",
    )

    private val retryableReasons = setOf(
        "empty_roots",
        "empty_nodes",
        "not_bill_page",
        "no_amount",
    )

    private val resultShellHints = listOf(
        "完成", "返回商家", "支付", "付款", "账单", "零钱", "收款", "转账",
    )

    /** 是否为微信/支付宝核心支付应用。 */
    fun isCorePaymentApp(packageName: String): Boolean = packageName in corePaymentPackages

    /** 判断首探未命中后是否应安排 450ms 二次重探。 */
    fun shouldRetryAfterSkip(
        expectedPkg: String,
        reason: String,
        allowRetry: Boolean,
        hasRecentCheckout: Boolean,
    ): Boolean {
        if (!isCorePaymentApp(expectedPkg)) return false
        if (reason == "no_amount") return true
        return (allowRetry || hasRecentCheckout) && reason in retryableReasons
    }

    /** 判断无障碍节点缺失或金额被系统屏蔽时，是否允许触发 API 30+ 静音截屏 OCR 兜底。 */
    fun shouldTriggerSilentOcrFallback(
        expectedPkg: String,
        reason: String,
        nodes: List<PageTextNode>,
        fromWindowChange: Boolean,
        hasRecentCheckout: Boolean,
    ): Boolean {
        if (!isCorePaymentApp(expectedPkg)) return false
        if (reason == "sensitive_page" || reason == "pending_checkout") return false

        val joined = if (nodes.isNotEmpty()) nodes.joinToString(" ") { it.text } else ""
        if (joined.isNotEmpty()) {
            if (AutoTextSanitizer.isHardSensitivePage(joined)) return false
            if (PaymentPageParser.containsPendingCheckoutMarker(joined)) return false
        }

        // 已明确命中「支付成功 / 付款成功」等完成锚点但金额未读到时，直接允许静音 OCR 补救。
        if (reason == "no_amount") return true

        val windowEligible = fromWindowChange || hasRecentCheckout
        if (!windowEligible) return false
        if (reason == "empty_roots" || reason == "empty_nodes") return true
        if (reason == "not_bill_page" && nodes.size <= 6) {
            return nodes.size <= 3 || resultShellHints.any { joined.contains(it) }
        }
        return false
    }
}
