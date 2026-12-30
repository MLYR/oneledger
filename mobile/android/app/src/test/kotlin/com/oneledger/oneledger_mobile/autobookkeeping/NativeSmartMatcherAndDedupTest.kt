package com.oneledger.oneledger_mobile.autobookkeeping

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 跨通道去重与 4 级账户/3 级分类智能匹配单元测试。 */
class NativeSmartMatcherAndDedupTest {

    private val accounts = listOf(
        AccountSnapshot("acc_cash", "现金", "cash"),
        AccountSnapshot("acc_wechat", "微信零钱", "wechat"),
        AccountSnapshot("acc_cmb", "招商银行信用卡", "credit_card"),
        AccountSnapshot("acc_alipay", "支付宝余额", "alipay"),
    )

    private val categories = listOf(
        CategorySnapshot("cat_food", null, "餐饮美食", "餐饮美食", "expense", 12),
        CategorySnapshot("cat_coffee", "cat_food", "咖啡饮品", "餐饮美食 / 咖啡饮品", "expense", 8),
        CategorySnapshot("cat_transport", null, "交通出行", "交通出行", "expense", 6),
        CategorySnapshot("cat_custom", null, "工作报销", "工作报销", "expense", 3),
        CategorySnapshot("cat_salary", null, "工资收入", "工资收入", "income", 2),
    )

    @Test
    fun dedupHardSuppressesWithin20sAndWarnsWithin120sOrHistory() {
        val dedup = CrossChannelDedup()
        val t0 = 1_760_000_000_000L
        val accCand = ParsedBillCandidate(
            channel = "accessibility",
            sourceApp = "wechat",
            packageName = "com.tencent.mm",
            pageKind = "payment_result",
            txType = "expense",
            amount = "38.50",
            merchant = "星巴克",
            paymentMethod = "零钱",
            note = "微信支付 · 星巴克",
            occurredAtMs = t0,
            rawSnippet = "支付成功",
            isBillDetailPage = false,
            pageSignature = "com.tencent.mm|payment_result|expense|38.50|星巴克",
        )
        assertTrue(dedup.evaluate(accCand, emptyList(), t0) is CrossChannelDedup.DedupResult.Allow)
        dedup.markEmitted(accCand, t0)

        // 1. 同一无障碍页面驻留 → 抑制
        val samePage = dedup.evaluate(accCand, emptyList(), t0 + 35_000L)
        assertTrue(samePage is CrossChannelDedup.DedupResult.Suppress)
        assertEquals("page_unchanged", (samePage as CrossChannelDedup.DedupResult.Suppress).reason)

        // 2. 10 秒后通知栏同金额到来 → 20s 硬抑制
        val notif10s = accCand.copy(channel = "notification", pageSignature = "notif|1")
        val hardSup = dedup.evaluate(notif10s, emptyList(), t0 + 10_000L)
        assertTrue(hardSup is CrossChannelDedup.DedupResult.Suppress)
        assertEquals("cross_channel_20s", (hardSup as CrossChannelDedup.DedupResult.Suppress).reason)

        // 3. 45 秒后通知栏同金额到来 → 放行但标「疑似重复」
        val warn45s = dedup.evaluate(notif10s.copy(occurredAtMs = t0 + 45_000L), emptyList(), t0 + 45_000L)
        assertTrue(warn45s is CrossChannelDedup.DedupResult.AllowWithWarning)

        // 4. 命中近 30 天历史已入账记录（±120s）→ 放行并提醒疑似重复
        dedup.reset()
        val history = listOf(RecentTxDigest("expense", "38.50", t0 - 60_000L, "微信支付 · 星巴克"))
        val histWarn = dedup.evaluate(accCand, history, t0)
        assertTrue(histWarn is CrossChannelDedup.DedupResult.AllowWithWarning)
    }

    @Test
    fun matcherPrioritizesHistoryThenRuleThenDictionaryAndDowngradesDuplicateSilentRule() {
        val silentRule = RuleSnapshot(
            ruleId = "r_silent",
            name = "咖啡小额白名单",
            channelFilter = "any",
            sourceAppFilter = "any",
            keywords = listOf("星巴克"),
            excludeKeywords = emptyList(),
            txType = "expense",
            action = "silent_auto_save",
            enabled = true,
            maxAmount = "50.00",
            defaultAccountId = null,
            defaultCategoryId = "cat_transport",
            defaultCategoryName = "交通出行",
            noteTemplate = null,
        )
        val snapshot = CatalogSnapshot(
            accounts = accounts,
            categories = categories,
            rules = listOf(silentRule),
            merchantCategoryMap = mapOf(
                "星巴克" to MerchantCategoryEntry("cat_custom", "工作报销", "expense", 100L),
            ),
            recentTransactions = emptyList(),
        )
        val cand = ParsedBillCandidate(
            channel = "accessibility",
            sourceApp = "wechat",
            packageName = "com.tencent.mm",
            pageKind = "payment_result",
            txType = "expense",
            amount = "38.50",
            merchant = "星巴克(万象城店)",
            paymentMethod = "招商银行信用卡(1234)",
            note = "微信支付 · 星巴克(万象城店)",
            occurredAtMs = 1_760_000_000_000L,
            rawSnippet = "支付成功",
            isBillDetailPage = false,
            pageSignature = "sig",
        )

        // 历史商户学习优先于规则默认分类；paymentMethod 匹配招行信用卡。
        val draft = NativeSmartMatcher.match(cand, snapshot, AutoConfigState(), CrossChannelDedup.DedupResult.Allow)
        assertNotNull(draft)
        assertEquals("acc_cmb", draft!!.accountId)
        assertEquals("cat_custom", draft.categoryId)
        assertEquals("silent_auto_save", draft.action)
        assertFalse(draft.isPossibleDuplicate)

        // 疑似重复时强制将 silent_auto_save 降级为 confirm_overlay。
        val dupDraft = NativeSmartMatcher.match(
            cand, snapshot, AutoConfigState(),
            CrossChannelDedup.DedupResult.AllowWithWarning("疑似重复"),
        )
        assertEquals("confirm_overlay", dupDraft!!.action)
        assertTrue(dupDraft.isPossibleDuplicate)

        // 无历史学习且无规则默认分类时命中内置中文词库。
        val noHistorySnap = snapshot.copy(
            merchantCategoryMap = emptyMap(),
            rules = listOf(silentRule.copy(defaultCategoryId = null, defaultCategoryName = null)),
        )
        val dictDraft = NativeSmartMatcher.match(cand, noHistorySnap, AutoConfigState(), CrossChannelDedup.DedupResult.Allow)
        assertEquals("cat_coffee", dictDraft!!.categoryId)
    }

    @Test
    fun resolvesConflictingBankSubProductAndLearnedAccountsPrecisely() {
        val realAccounts = listOf(
            AccountSnapshot("a_alipay", "支付宝", "alipay"),
            AccountSnapshot("a_cmb", "招商银行", "bank"),
            AccountSnapshot("a_ccb", "建设银行", "bank"),
            AccountSnapshot("a_cmb_cc", "招行信用卡", "credit_card"),
            AccountSnapshot("a_wx", "微信零钱", "wechat"),
            AccountSnapshot("a_cmb_debit", "招商银行储蓄卡", "bank"),
            AccountSnapshot("a_yeb", "支付宝余额宝", "alipay"),
            AccountSnapshot("a_lqt", "微信零钱通", "wechat"),
        )
        val baseRule = RuleSnapshot(
            "r1", "test", "any", "any", emptyList(), emptyList(), "expense", "confirm_overlay",
            true, null, null, null, null, null,
        )
        val baseSnap = CatalogSnapshot(accounts = realAccounts, categories = categories, rules = listOf(baseRule))
        fun cand(sourceApp: String, pm: String?) = ParsedBillCandidate(
            channel = "accessibility", sourceApp = sourceApp, packageName = "", pageKind = "bill_detail",
            txType = "expense", amount = "14.90", merchant = "测试商户", paymentMethod = pm,
            note = "测试", occurredAtMs = 1_760_000_000_000L, rawSnippet = "", isBillDetailPage = true, pageSignature = "s",
        )

        assertEquals("a_ccb", NativeSmartMatcher.resolveAccount(cand("alipay", "建设银行储蓄卡(4732) >"), baseRule, baseSnap, AutoConfigState())?.id)
        assertEquals("a_cmb_cc", NativeSmartMatcher.resolveAccount(cand("alipay", "招商银行信用卡(8888)"), baseRule, baseSnap, AutoConfigState())?.id)
        assertEquals("a_cmb_debit", NativeSmartMatcher.resolveAccount(cand("alipay", "招商银行储蓄卡(1234)"), baseRule, baseSnap, AutoConfigState())?.id)
        assertEquals("a_yeb", NativeSmartMatcher.resolveAccount(cand("alipay", "支付宝余额宝"), baseRule, baseSnap, AutoConfigState())?.id)
        assertEquals("a_lqt", NativeSmartMatcher.resolveAccount(cand("wechat", "微信零钱通"), baseRule, baseSnap, AutoConfigState())?.id)
        // 未录入银行卡不可瞎选招商银行，回退至来源 App 主户「支付宝」。
        assertEquals("a_alipay", NativeSmartMatcher.resolveAccount(cand("alipay", "工商银行储蓄卡(9999)"), baseRule, baseSnap, AutoConfigState())?.id)

        // 历史学习映射优先级最高。
        val learnedSnap = baseSnap.copy(
            paymentMethodAccountMap = mapOf(
                AutoTextSanitizer.normalizePaymentMethodKey("建设银行储蓄卡(4732) >") to
                    PaymentMethodAccountEntry("a_alipay", "支付宝", 999L),
            ),
        )
        assertEquals("a_alipay", NativeSmartMatcher.resolveAccount(cand("alipay", "建设银行储蓄卡(4732)"), baseRule, learnedSnap, AutoConfigState())?.id)
    }

    @Test
    fun prioritizesSpecificSourceAppRuleOverGenericBankRule() {
        val bankRuleFirst = RuleSnapshot(
            ruleId = "preset_bank_unionpay",
            name = "招行/云闪付/银行通知",
            channelFilter = "any",
            sourceAppFilter = "any",
            keywords = listOf("建设银行", "消费"),
            excludeKeywords = emptyList(),
            txType = "expense",
            action = "confirm_overlay",
            enabled = true,
            maxAmount = null,
            defaultAccountId = null,
            defaultCategoryId = "cat_transport",
            defaultCategoryName = "交通出行",
            noteTemplate = null,
        )
        val alipayRuleSecond = RuleSnapshot(
            ruleId = "preset_alipay_page",
            name = "支付宝全通道识别",
            channelFilter = "any",
            sourceAppFilter = "alipay",
            keywords = emptyList(),
            excludeKeywords = emptyList(),
            txType = "expense",
            action = "confirm_overlay",
            enabled = true,
            maxAmount = null,
            defaultAccountId = null,
            defaultCategoryId = null,
            defaultCategoryName = null,
            noteTemplate = null,
        )
        val snapshot = CatalogSnapshot(
            accounts = accounts,
            categories = categories,
            rules = listOf(bankRuleFirst, alipayRuleSecond),
        )
        val cand = ParsedBillCandidate(
            channel = "accessibility",
            sourceApp = "alipay",
            packageName = "com.eg.android.AlipayGphone",
            pageKind = "bill_detail",
            txType = "expense",
            amount = "14.90",
            merchant = "充电支付",
            paymentMethod = "建设银行储蓄卡(4732)",
            note = "支付宝 · 充电支付",
            occurredAtMs = 1_760_000_000_000L,
            rawSnippet = "付款方式 建设银行储蓄卡(4732)",
            isBillDetailPage = true,
            pageSignature = "alipay|14.90",
        )
        val draft = NativeSmartMatcher.match(cand, snapshot, AutoConfigState(), CrossChannelDedup.DedupResult.Allow)
        assertNotNull(draft)
        assertEquals("preset_alipay_page", draft!!.ruleId)
        assertEquals("支付宝全通道识别", draft.ruleName)
    }
}
