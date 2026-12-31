package com.oneledger.oneledger_mobile.autobookkeeping

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 无障碍重探与静音截屏 OCR 兜底策略单元测试（BUG-35）。 */
class AccessibilityFallbackPolicyTest {

    @Test
    fun retriesAndFallsBackForEmptyNoAmountAndSparseResultShell() {
        val wx = "com.tencent.mm"
        // 空节点：窗口切换或刚退出结账态均允许重试与静音 OCR。
        assertTrue(AccessibilityFallbackPolicy.shouldRetryAfterSkip(wx, "empty_nodes", allowRetry = true, hasRecentCheckout = false))
        assertTrue(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx, "empty_nodes", emptyList(), fromWindowChange = true, hasRecentCheckout = false,
            ),
        )
        assertTrue(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx, "empty_roots", emptyList(), fromWindowChange = false, hasRecentCheckout = true,
            ),
        )

        // 已命中完成态锚点但金额缺失（如局部屏蔽）：即便非窗口切换也允许补探与静音 OCR。
        val amountHiddenNodes = listOf(
            PageTextNode("支付成功", 360, 120, 720, 180),
            PageTextNode("完成", 380, 1800, 700, 1900),
        )
        assertTrue(AccessibilityFallbackPolicy.shouldRetryAfterSkip(wx, "no_amount", allowRetry = false, hasRecentCheckout = false))
        assertTrue(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx, "no_amount", amountHiddenNodes, fromWindowChange = false, hasRecentCheckout = false,
            ),
        )

        // 稀疏结果页壳（仅暴露「完成」或 4~6 节点含「返回商家/支付」提示）。
        assertTrue(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx,
                "not_bill_page",
                listOf(PageTextNode("完成", 380, 1800, 700, 1900)),
                fromWindowChange = true,
                hasRecentCheckout = false,
            ),
        )
        assertTrue(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx,
                "not_bill_page",
                listOf(
                    PageTextNode("秦椒长安面馆", 300, 400, 760, 460),
                    PageTextNode("返回商家", 360, 1700, 720, 1780),
                    PageTextNode("商家优惠", 320, 900, 740, 950),
                    PageTextNode("会员积分", 320, 980, 740, 1030),
                ),
                fromWindowChange = false,
                hasRecentCheckout = true,
            ),
        )
    }

    @Test
    fun blocksSensitivePendingChatAndNonCoreAppsFromScreenshot() {
        val wx = "com.tencent.mm"
        // 普通微信聊天页（节点 > 6）：绝不触发静音截屏。
        val chatNodes = (1..8).map { idx -> PageTextNode("聊天消息 $idx", 100, idx * 120, 800, idx * 120 + 60) }
        assertFalse(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx, "not_bill_page", chatNodes, fromWindowChange = true, hasRecentCheckout = true,
            ),
        )

        // 密码 / 验证码 / CVV 硬敏感页：即使 reason=no_amount 也严禁截屏。
        val passwordNodes = listOf(
            PageTextNode("请输入支付密码", 260, 400, 820, 460),
            PageTextNode("完成", 360, 1800, 720, 1880),
        )
        assertFalse(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx, "no_amount", passwordNodes, fromWindowChange = true, hasRecentCheckout = true,
            ),
        )
        val otpNodes = listOf(
            PageTextNode("短信验证码", 260, 400, 820, 460),
            PageTextNode("支付成功", 360, 120, 720, 180),
        )
        assertFalse(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx, "sensitive_page", otpNodes, fromWindowChange = true, hasRecentCheckout = true,
            ),
        )

        // 待付款确认页（立即支付 / 指纹支付）：绝不截屏。
        val pendingNodes = listOf(
            PageTextNode("指纹支付", 300, 600, 760, 660),
            PageTextNode("立即支付", 300, 1800, 760, 1880),
        )
        assertFalse(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx, "pending_checkout", pendingNodes, fromWindowChange = true, hasRecentCheckout = true,
            ),
        )
        assertFalse(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                wx, "no_amount", pendingNodes, fromWindowChange = true, hasRecentCheckout = true,
            ),
        )

        // 非核心支付 App（如美团/京东）：不走静音截屏兜底。
        assertFalse(AccessibilityFallbackPolicy.shouldRetryAfterSkip("com.sankuai.meituan", "empty_nodes", true, true))
        assertFalse(
            AccessibilityFallbackPolicy.shouldTriggerSilentOcrFallback(
                "com.sankuai.meituan", "empty_nodes", emptyList(), fromWindowChange = true, hasRecentCheckout = true,
            ),
        )
    }
}
