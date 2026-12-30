package com.oneledger.oneledger_mobile.autobookkeeping

/**
 * 通知栏与银行动账短信解析器（纯 Kotlin，覆盖主流支付、15+ 银行 App 与短信）。
 */
object NotificationBillParser {

    private val bankPackages = setOf(
        "cmb.pb",
        "com.icbc",
        "com.chinamworld.main",
        "com.android.bankabc",
        "com.chinamworld.bocmbci",
        "com.bankcomm.Bankcomm",
        "com.yitong.mbank.psbc",
        "com.ecitic.bank.mobile",
        "com.cgbchina.xpt",
        "com.pingan.paces.ccms",
        "com.cib.cibmb",
        "com.cebbank.mobile.cemb",
        "cn.com.spdb.mobilebank.per",
        "cn.com.cmbc.newmbank",
        "com.hxb.mobile.bank",
        "com.bosc.mobilebank",
        "com.bob.mobilebank",
    )

    private val smsPackages = setOf(
        "com.android.mms",
        "com.google.android.apps.messaging",
        "com.huawei.message",
        "com.xiaomi.mms",
        "com.samsung.android.messaging",
        "com.coloros.mms",
        "com.vivo.mms",
        "com.hihonor.mms",
    )

    private val bankNameMarkers = listOf(
        "招商银行", "招行", "工商银行", "工行", "建设银行", "建行",
        "农业银行", "农行", "中国银行", "中行", "交通银行", "交行",
        "邮储银行", "中信银行", "广发银行", "平安银行", "兴业银行",
        "光大银行", "浦发银行", "民生银行", "华夏银行", "北京银行", "上海银行",
        "云闪付", "信用卡", "借记卡", "储蓄卡",
    )

    private val genericBankTitles = listOf(
        "动账通知", "交易提醒", "消费提醒", "入账提醒", "信用卡提醒", "云闪付",
    )

    private val wechatPaymentTitles = listOf(
        "微信支付", "微信收款助手", "服务通知", "零钱",
    )

    private val wechatPaymentPatterns = listOf(
        "已支付", "付款金额", "收款到账", "微信支付收款", "微信支付凭证",
        "支付成功", "扣款成功", "退款已到账",
    )

    private val txKeywords = listOf(
        "支付", "付款", "扣款", "消费", "收款", "到账", "转账",
        "收入", "退款", "入账", "支出", "还款",
    )

    private val bankCardTailRegex = Regex(
        "([\\u4e00-\\u9fa5]{2,8}(?:银行|招行|工行|建行|农行|中行|交行))(?:信用卡|储蓄卡|借记卡|尾号)?\\s*[(（]?\\s*(?:尾号)?\\s*(\\d{4})\\s*[)）]?"
    )
    private val genericTailRegex = Regex("尾号\\s*(\\d{4})\\s*的?(信用卡|储蓄卡|借记卡)?")
    private val smsBankBracketRegex = Regex("【([^】]{2,12})】")

    /** 解析单条通知/短信，返回候选动账单或跳过原因。 */
    fun parse(
        packageName: String,
        titleRaw: String,
        bodyRaw: String,
        timestampMs: Long = System.currentTimeMillis(),
    ): ParseOutcome {
        val title = titleRaw.trim()
        val body = bodyRaw.trim()
        if (title.isEmpty() && body.isEmpty()) {
            return ParseOutcome.Skipped("empty_notification", "空通知")
        }
        val combined = "$title $body".trim()
        if (AutoTextSanitizer.isHardSensitivePage(combined, hasCompletedAnchor = false)) {
            return ParseOutcome.Skipped("sensitive_notification", "命中验证码或密码敏感词")
        }

        val sourceApp = resolveSourceApp(packageName, title, combined)
            ?: return ParseOutcome.Skipped("unsupported_source", "非目标动账通知来源")

        // 微信通知额外校验标题或支付凭证正文，防止普通聊天消息含金额被误抓。
        if (sourceApp == "wechat" && !isWechatPaymentNotification(title, body)) {
            return ParseOutcome.Skipped("wechat_non_payment", "疑似普通微信聊天通知")
        }
        if (txKeywords.none { combined.contains(it) }) {
            return ParseOutcome.Skipped("no_tx_keyword", "缺少动账关键词")
        }

        val amount = AutoTextSanitizer.extractAmount(combined, fromOcr = false)
            ?: return ParseOutcome.Skipped("no_amount", "通知中未提取到有效金额")
        val txType = AutoTextSanitizer.detectDirection(combined)
        val merchant = AutoTextSanitizer.extractMerchant(combined)
        val paymentMethod = extractPaymentMethod(sourceApp, combined)
        val sanitized = AutoTextSanitizer.sanitizeSnippet(combined)
        val note = if (!merchant.isNullOrBlank()) {
            "${sourceAppDisplayLabel(sourceApp)} · $merchant"
        } else {
            AutoTextSanitizer.sanitizeSnippet(title.ifEmpty { sourceAppDisplayLabel(sourceApp) }, maxLen = 40)
        }
        val signature = "notif|$packageName|$txType|$amount|${AutoTextSanitizer.normalizeMerchantKey(merchant)}"

        return ParseOutcome.Matched(
            ParsedBillCandidate(
                channel = "notification",
                sourceApp = sourceApp,
                packageName = packageName,
                pageKind = "notification",
                txType = txType,
                amount = amount,
                merchant = merchant,
                paymentMethod = paymentMethod,
                note = note,
                occurredAtMs = timestampMs,
                rawSnippet = sanitized,
                isBillDetailPage = false,
                pageSignature = signature,
            ),
        )
    }

    private fun resolveSourceApp(pkg: String, title: String, combined: String): String? = when {
        pkg == "com.tencent.mm" -> "wechat"
        pkg == "com.eg.android.AlipayGphone" -> "alipay"
        pkg == "com.unionpay" -> "unionpay"
        pkg in bankPackages -> "bank"
        pkg in smsPackages && bankNameMarkers.any { combined.contains(it) } ->
            if (combined.contains("云闪付")) "unionpay" else "bank"
        genericBankTitles.any { title.contains(it) } ||
            bankNameMarkers.any { title.contains(it) } ->
            if (title.contains("云闪付") || combined.contains("云闪付")) "unionpay" else "bank"
        else -> null
    }

    private fun isWechatPaymentNotification(title: String, body: String): Boolean =
        wechatPaymentTitles.any { title.contains(it) } ||
            wechatPaymentPatterns.any { body.contains(it) }

    private fun extractPaymentMethod(sourceApp: String, combined: String): String? {
        bankCardTailRegex.find(combined)?.let { m ->
            val bank = m.groupValues[1]
            val tail = m.groupValues[2]
            return "$bank($tail)"
        }
        val bracketBank = smsBankBracketRegex.find(combined)?.groupValues?.getOrNull(1)
        val genericTail = genericTailRegex.find(combined)
        if (genericTail != null) {
            val tail = genericTail.groupValues[1]
            val cardType = genericTail.groupValues[2]
            val prefix = bracketBank ?: ""
            return "$prefix$cardType($tail)".trim()
        }
        return when (sourceApp) {
            "wechat" -> if (combined.contains("零钱通")) "零钱通" else "微信零钱"
            "alipay" -> when {
                combined.contains("花呗") -> "花呗"
                combined.contains("余额宝") -> "余额宝"
                else -> "支付宝"
            }
            "unionpay" -> "云闪付"
            else -> bracketBank
        }
    }
}
