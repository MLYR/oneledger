package com.oneledger.oneledger_mobile.autobookkeeping

import java.math.BigDecimal
import java.math.RoundingMode

/**
 * 纯 Kotlin 文本清洗、敏感屏识别与 `BigDecimal` 金额规范化工具。
 *
 * 严格避免使用 `Double` 处理任何金额；不输出任何明文敏感信息。
 */
object AutoTextSanitizer {

    // 仅命中硬敏感输入提示时拦截，不把「免密支付 / 口令红包 / 安全保障」误杀。
    private val hardSensitiveMarkers = listOf(
        "验证码",
        "动态码",
        "校验码",
        "安全码",
        "请输入支付密码",
        "输入支付密码",
        "登录密码",
        "交易密码",
        "输入密码",
        "CVV",
        "CVC",
    )

    // 完成后页脚仍可能偶现「安全保障」或「免密支付」，若已有完成态锚点则放行。
    private val completedAnchors = listOf(
        "支付成功",
        "付款成功",
        "交易成功",
        "收款成功",
        "退款成功",
        "转账成功",
        "账单详情",
        "交易详情",
        "已全额退款",
        "已收款",
        "已收钱",
        "已存入零钱",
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
        "已收钱",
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

    // 方向判定前先剥离应用名与固定字段标签，避免「微信支付」判支出或「收款方」判收入。
    private val directionNoisePhrases = listOf(
        "微信支付收款助手",
        "微信支付",
        "支付宝",
        "收款方全称",
        "收款方备注",
        "收款方式",
        "收款账户",
        "收款方",
        "付款方式",
        "付款方",
        "支付方式",
        "扣款方式",
        "收款码",
        "付款码",
    )

    private val longDigitsRegex = Regex("\\d{10,}")
    private val whitespaceRegex = Regex("\\s+")
    private val stripBranchSuffixRegex = Regex("[（(].*?[)）]$")
    private val nonKeyCharsRegex = Regex("[\\s·•.,，。:：;；/\\-_]")
    private val anchoredAmountRegex = Regex(
        "(?:¥|￥|RMB|CNY|人民币|金额|实付|实付款|支付|付款|扣款|消费|收款|到账|入账|退款)\\s*[:：]?\\s*([-+−–—－]?\\s*[0-9]{1,9}(?:,[0-9]{3})*(?:\\.[0-9]{1,2})?)",
        RegexOption.IGNORE_CASE,
    )
    private val yuanAmountRegex = Regex("([0-9]{1,9}(?:,[0-9]{3})*(?:\\.[0-9]{1,2})?)\\s*元")
    private val decimalAmountRegex = Regex("([0-9]{1,9}(?:,[0-9]{3})*\\.[0-9]{2})")
    private val merchantPatterns = listOf(
        Regex("向([^\\s，,。；;：:]{1,24}?)(?:付款|支付|转账)"),
        Regex("在([^\\s，,。；;：:]{1,24}?)(?:消费|支付|下单)"),
        Regex("(?:商户全称|商户名称|商户|收款方|交易对象)\\s*[:：]\\s*([^\\n，,。；;]{1,28})"),
    )

    private val maxSupportedAmount = BigDecimal("999999999.99")

    /**
     * 判断是否为硬敏感屏（纯验证码 / 输密码 / CVV 页面）。
     * 即使包含「支付密码」字样，只要页面本身是已完成的支付结果/账单详情页也不误杀。
     */
    fun isHardSensitivePage(fullText: String, hasCompletedAnchor: Boolean = hasCompletedAnchor(fullText)): Boolean {
        val upper = fullText.uppercase()
        val hitsHardMarker = hardSensitiveMarkers.any { upper.contains(it.uppercase()) }
        if (!hitsHardMarker) return false
        // 验证码/动态码/CVV 即使和「付款」字样共现仍视为敏感，仅完成态账单豁免密码说明文案。
        val hitsStrictSecret = upper.contains("验证码") ||
            upper.contains("动态码") ||
            upper.contains("校验码") ||
            upper.contains("CVV") ||
            upper.contains("CVC") ||
            upper.contains("请输入支付密码") ||
            upper.contains("输入支付密码")
        if (hitsStrictSecret && !hasCompletedAnchor) return true
        return !hasCompletedAnchor
    }

    /** 兼容旧调用的敏感词检测（用于通知短信快速丢弃验证码类通知）。 */
    fun containsSensitiveMarker(text: String): Boolean = isHardSensitivePage(text)

    /** 检查文本是否包含明确已完成交易的锚点词。 */
    fun hasCompletedAnchor(text: String): Boolean = completedAnchors.any { text.contains(it) }

    /** 压缩空白并掩码 10 位及以上连续数字（订单号/卡号等），限制摘要长度。 */
    fun sanitizeSnippet(raw: String, maxLen: Int = 220): String {
        val collapsed = raw.replace(whitespaceRegex, " ").trim()
        val masked = collapsed.replace(longDigitsRegex, "****")
        return if (masked.length > maxLen) masked.substring(0, maxLen) else masked
    }

    /**
     * 将候选金额文本规范化为正数两位小数十进制字符串（`BigDecimal`）。
     * 仅在 OCR 模式下对数字主体内的 `Q/O/o -> 0`、`I/l -> 1` 做容错修复。
     */
    fun normalizeAmountCandidate(raw: String, fromOcr: Boolean = false): String? {
        var cleaned = raw
            .replace(",", "")
            .replace("，", "")
            .replace("¥", "")
            .replace("￥", "")
            .replace("RMB", "", ignoreCase = true)
            .replace("CNY", "", ignoreCase = true)
            .replace("元", "")
            .replace(" ", "")
            .replace("−", "-")
            .replace("–", "-")
            .replace("—", "-")
            .replace("－", "-")
            .trim()
        if (cleaned.startsWith("+") || cleaned.startsWith("-")) {
            cleaned = cleaned.substring(1)
        }
        if (fromOcr) {
            cleaned = cleaned
                .replace('Q', '0')
                .replace('O', '0')
                .replace('o', '0')
                .replace('I', '1')
                .replace('l', '1')
        }
        if (!Regex("^\\d{1,9}(\\.\\d{1,2})?$").matches(cleaned)) return null
        return try {
            val decimal = BigDecimal(cleaned)
            if (decimal.compareTo(BigDecimal.ZERO) <= 0 || decimal.compareTo(maxSupportedAmount) > 0) {
                null
            } else {
                decimal.setScale(2, RoundingMode.HALF_UP).toPlainString()
            }
        } catch (_: NumberFormatException) {
            null
        }
    }

    /** 从整段文本中按优先级提取首个正数金额（`BigDecimal` 两位小数）。 */
    fun extractAmount(text: String, fromOcr: Boolean = false): String? {
        val candidates = listOf(anchoredAmountRegex, yuanAmountRegex, decimalAmountRegex)
        for (regex in candidates) {
            val match = regex.find(text) ?: continue
            val group = match.groupValues.getOrNull(1) ?: continue
            val normalized = normalizeAmountCandidate(group, fromOcr = fromOcr)
            if (normalized != null) return normalized
        }
        return null
    }

    /** 判定交易收支方向，先剥离含冲突子串的渠道/角色词。 */
    fun detectDirection(text: String, fallback: String = "expense"): String {
        var cleaned = text
        for (phrase in directionNoisePhrases) {
            cleaned = cleaned.replace(phrase, "")
        }
        val hasIncome = incomeMarkers.any { cleaned.contains(it) }
        val hasExpense = expenseMarkers.any { cleaned.contains(it) }
        return when {
            hasIncome && !hasExpense -> "income"
            hasExpense && !hasIncome -> "expense"
            else -> fallback
        }
    }

    /** 基于常见动账句式提取商户名，若含敏感字样则忽略。 */
    fun extractMerchant(text: String): String? {
        for (pattern in merchantPatterns) {
            val raw = pattern.find(text)?.groupValues?.getOrNull(1)?.trim()
            if (!raw.isNullOrEmpty() && !containsSensitiveMarker(raw)) {
                return sanitizeSnippet(raw, maxLen = 40)
            }
        }
        return null
    }

    /** 规范化商户键用于历史分类学习匹配（去分店括号与标点空白）。 */
    fun normalizeMerchantKey(merchant: String?): String {
        val base = merchant?.trim()?.lowercase().orEmpty()
        if (base.isEmpty()) return ""
        val withoutBranch = base.replace(stripBranchSuffixRegex, "")
        val compact = withoutBranch.replace(nonKeyCharsRegex, "")
        return compact.ifEmpty { base.replace(nonKeyCharsRegex, "") }
    }

    /** 规范化支付方式键（剔除箭头空白、统一银行简称并保留尾号 4 位）。 */
    fun normalizePaymentMethodKey(paymentMethod: String?): String {
        val cleaned = cleanPaymentMethodText(paymentMethod)
        if (cleaned.isEmpty()) return ""
        return normalizeBankAliases(cleaned.lowercase())
            .replace(Regex("[\\s·•.,，。:：;；/\\-_()]"), "")
    }

    /** 清理支付方式文案末尾导航箭头（如 `建设银行储蓄卡(4732) >`）。 */
    fun cleanPaymentMethodText(raw: String?): String = raw
        ?.replace(Regex("[>›»＞]+$"), "")
        ?.replace(whitespaceRegex, " ")
        ?.trim()
        .orEmpty()

    /** 将常见银行简称统一为全称，避免「招行」与「招商银行」失配。 */
    fun normalizeBankAliases(text: String): String = text
        .replace("招行", "招商银行")
        .replace("建行", "建设银行")
        .replace("工行", "工商银行")
        .replace("农行", "农业银行")
        .replace("中行", "中国银行")
        .replace("交行", "交通银行")
        .replace("邮储", "邮政储蓄银行")

    /** 使用 `BigDecimal` 安全比较金额是否超过规则上限（`amount > limit`）。 */
    fun exceedsAmountLimit(amount: String, limit: String?): Boolean {
        if (limit.isNullOrBlank()) return false
        return try {
            BigDecimal(amount).compareTo(BigDecimal(limit.trim())) > 0
        } catch (_: NumberFormatException) {
            false
        }
    }

    /** 格式化带千分位与 `¥` 的展示金额（纯十进制字符串处理）。 */
    fun formatCurrencyDisplay(amount: String): String =
        formatCurrencyWithSymbol(amount = amount, currency = "CNY", privacyMode = false)

    /** 币种代码到展示符号的统一映射。 */
    fun currencySymbol(currency: String): String = when (currency.trim().uppercase()) {
        "USD" -> "$"
        "HKD" -> "HK$"
        "EUR" -> "€"
        "GBP" -> "£"
        "JPY" -> "¥"
        else -> "¥"
    }

    /** 按币种与隐私模式格式化金额（纯 `BigDecimal` 与字符串分组，零 `Double`，隐私模式不泄负号）。 */
    fun formatCurrencyWithSymbol(
        amount: String,
        currency: String,
        privacyMode: Boolean = false,
    ): String {
        val symbol = currencySymbol(currency)
        if (privacyMode) return "${symbol}****"
        val cleaned = amount
            .replace(",", "")
            .replace("，", "")
            .replace("−", "-")
            .replace("–", "-")
            .replace("—", "-")
            .replace("－", "-")
            .trim()
        val decimal = try {
            if (cleaned.isEmpty()) BigDecimal.ZERO else BigDecimal(cleaned)
        } catch (_: NumberFormatException) {
            BigDecimal.ZERO
        }.setScale(2, RoundingMode.HALF_UP)
        val isNeg = decimal.signum() < 0
        val plain = decimal.abs().toPlainString()
        val parts = plain.split(".")
        val intPart = parts[0]
        val fracPart = parts.getOrElse(1) { "00" }.padEnd(2, '0').take(2)
        val grouped = buildString {
            for (i in intPart.indices) {
                if (i > 0 && (intPart.length - i) % 3 == 0) append(',')
                append(intPart[i])
            }
        }
        return if (isNeg) "-$symbol$grouped.$fracPart" else "$symbol$grouped.$fracPart"
    }
}
