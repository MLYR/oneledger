package com.oneledger.oneledger_mobile.autobookkeeping

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import kotlin.math.abs

/**
 * 统一的 `(text, Rect)` 几何账单模板解析器（纯 Kotlin）。
 *
 * 同时服务于无障碍节点树与端侧离线 OCR 识别结果：
 * 1. 按 `centerY` 动态行高聚类并合并拆裂的 `¥` / 符号与金额节点；
 * 2. 判定页面类型并排除待付款/购物车/商品详情页；
 * 3. 基于字框高度权重与优惠/余额语境过滤定位唯一主金额；
 * 4. 提取同行右侧或下一行的商户、支付方式、交易时间与收支方向。
 */
object PaymentPageParser {

    /** 13 个目标支付与消费应用白名单。 */
    val SUPPORTED_PACKAGES: Map<String, String> = mapOf(
        "com.tencent.mm" to "wechat",
        "com.eg.android.AlipayGphone" to "alipay",
        "com.unionpay" to "unionpay",
        "com.taobao.taobao" to "taobao",
        "com.tmall.wireless" to "taobao",
        "com.ss.android.ugc.aweme" to "douyin",
        "com.ss.android.ugc.aweme.lite" to "douyin",
        "com.ss.android.ugc.live" to "douyin",
        "com.sankuai.meituan" to "meituan",
        "com.sankuai.meituan.takeoutnew" to "meituan",
        "com.jingdong.app.mall" to "jd",
        "com.jd.jrapp" to "jd",
        "com.xunmeng.pinduoduo" to "pdd",
    )

    private val pendingRejectMarkers = listOf(
        "立即支付", "确认付款", "去支付", "提交订单", "加入购物车",
        "待付款", "确认交易", "指纹支付", "刷脸支付", "立即抢购",
    )

    private val amountNoiseMarkers = listOf(
        "优惠", "立减", "满减", "抵扣", "红包抵", "余额", "可用额度",
        "积分", "手续费", "服务费", "原价", "运费", "返现", "预计省",
        "已省", "折扣", "代金券", "优惠券", "已优惠", "总共省",
    )

    private val merchantLabels = listOf(
        "收款方全称", "商户全称", "商户名称", "收款方备注", "收款方",
        "交易对象", "商品说明", "商品名称", "商品", "商家", "对方账户",
    )

    private val paymentMethodLabels = listOf(
        "支付方式", "付款方式", "扣款方式", "支付渠道", "退款去向",
        "收款方式", "收款账户", "退款方式", "出资方式",
    )

    private val timeLabels = listOf(
        "支付时间", "交易时间", "转账时间", "创建时间", "收款时间",
        "退款时间", "付款时间", "到账时间",
    )

    private val genericTitles = setOf(
        "完成", "支付成功", "付款成功", "交易成功", "收款成功", "退款成功",
        "转账成功", "微信支付", "支付宝", "账单详情", "交易详情", "确定",
        "查看账单", "商家小程序", "推荐", "联系客服", "对此订单有疑问",
        "已支付", "已收款", "已全额退款", "返回商家", "我知道了", "关闭",
        "零钱", "更多", "分享", "服务", "客服",
    )

    private val signOrCurrencyOnlyRegex = Regex("^(?:[-+−–—－]|¥|￥|RMB|CNY)$", RegexOption.IGNORE_CASE)
    private val numericTokenRegex = Regex("[-+−–—－]?\\s*[¥￥]?\\s*([0-9QOoIl]{1,9}(?:[,，][0-9QOoIl]{3})*(?:\\.[0-9QOoIl]{1,2})?)")
    private val wechatTransferTitleRegex = Regex("转账[-−–—－]\\s*转给(.{1,24})")
    private val rawNumberStartRegex = Regex("^[0-9QOoIl]")
    private val fullTimePatterns = listOf(
        Regex("(\\d{4})[-/年](\\d{1,2})[-/月](\\d{1,2})日?\\s*(\\d{1,2}):(\\d{2})(?::(\\d{2}))?"),
        Regex("(\\d{1,2})月(\\d{1,2})日\\s*(\\d{1,2}):(\\d{2})(?::(\\d{2}))?"),
    )
    private val inlinePaymentRegex = Regex(
        "(零钱通|微信零钱|零钱|余额宝|花呗分期|花呗|白条|信用卡\\([0-9]{4}\\)|储蓄卡\\([0-9]{4}\\)|[\\u4e00-\\u9fa5]{2,8}银行(?:信用卡|储蓄卡|借记卡)?(?:\\([0-9]{4}\\))?)"
    )

    private data class VisualRow(
        val nodes: List<PageTextNode>,
        val centerY: Int,
        val mergedText: String,
    )

    private data class AmountCandidate(
        val amount: String,
        val hasPositiveSign: Boolean,
        val hasNegativeSign: Boolean,
        val rowIndex: Int,
        val node: PageTextNode,
        val score: Int,
    )

    /** 判定页面文本是否包含待付款/购物车等结账前阻断词（供无障碍兜底策略复用）。 */
    fun containsPendingCheckoutMarker(text: String): Boolean =
        pendingRejectMarkers.any { text.contains(it) }

    /**
     * 解析一帧几何节点列表，返回候选动账单或跳过原因。
     */
    fun parse(
        nodes: List<PageTextNode>,
        channel: String,
        packageName: String = "",
        recognizeBillDetail: Boolean = true,
        nowMs: Long = System.currentTimeMillis(),
    ): ParseOutcome {
        val validNodes = nodes.filter { it.text.isNotBlank() && it.width > 0 && it.height > 0 }
        if (validNodes.isEmpty()) {
            return ParseOutcome.Skipped("empty_nodes", "未提取到有效可见文本")
        }
        val fromOcr = channel == "ocr"
        val rows = clusterIntoRows(validNodes)
        val fullText = rows.joinToString("\n") { it.mergedText }
        val flatText = rows.joinToString(" ") { it.mergedText }
        val hasCompleted = AutoTextSanitizer.hasCompletedAnchor(flatText)

        if (AutoTextSanitizer.isHardSensitivePage(fullText, hasCompleted)) {
            return ParseOutcome.Skipped("sensitive_page", "命中硬敏感验证页面，已跳过")
        }

        val sourceApp = resolveSourceApp(packageName, flatText)
        val pageKind = classifyPageKind(flatText, hasCompleted)
            ?: return ParseOutcome.Skipped(
                if (pendingRejectMarkers.any { flatText.contains(it) }) "pending_checkout" else "not_bill_page",
                "非已完成动账页面",
            )

        val isBillDetail = pageKind == "bill_detail"
        if (isBillDetail && !recognizeBillDetail) {
            return ParseOutcome.Skipped("bill_detail_disabled", "已关闭账单详情页识别")
        }

        val primary = pickPrimaryAmount(rows, fromOcr = fromOcr)
            ?: return ParseOutcome.Skipped("no_amount", "未定位到有效主交易金额")

        val merchant = extractMerchant(rows, primary)
        val paymentMethod = extractPaymentMethod(rows, flatText)
        val occurredAtMs = extractOccurredAtMs(rows, flatText, nowMs)
        val txType = resolveDirection(pageKind, flatText, primary)
        val snippet = AutoTextSanitizer.sanitizeSnippet(flatText)
        val note = buildDefaultNote(sourceApp, pageKind, merchant)
        val signature = "$packageName|$pageKind|$txType|${primary.amount}|${AutoTextSanitizer.normalizeMerchantKey(merchant)}"

        return ParseOutcome.Matched(
            ParsedBillCandidate(
                channel = channel,
                sourceApp = sourceApp,
                packageName = packageName,
                pageKind = pageKind,
                txType = txType,
                amount = primary.amount,
                merchant = merchant,
                paymentMethod = paymentMethod,
                note = note,
                occurredAtMs = occurredAtMs,
                rawSnippet = snippet,
                isBillDetailPage = isBillDetail,
                pageSignature = signature,
            ),
        )
    }

    /** 按动态 `centerY` 阈值聚类成视觉行，并合并相邻货币符/正负号与数字节点。 */
    private fun clusterIntoRows(nodes: List<PageTextNode>): List<VisualRow> {
        val rawHeights = nodes.map { it.height }.sorted()
        // 优先过滤头像内微字 OCR 碎片（height < 24），避免拉低行聚类阈值拆裂 `¥` 与主金额。
        val bodyHeights = rawHeights.filter { it >= 24 }
        val heights = bodyHeights.ifEmpty { rawHeights }
        val medianHeight = heights[heights.size / 2].coerceAtLeast(16)
        // 合并大字号金额旁较矮的独立负号/货币符，确保 `-` + `20.00` 同行合并。
        val yTolerance = (medianHeight * 0.85).toInt().coerceAtLeast(18)

        val sorted = nodes.sortedWith(compareBy<PageTextNode> { it.centerY }.thenBy { it.left })
        val buckets = mutableListOf<MutableList<PageTextNode>>()
        val centers = mutableListOf<Int>()

        for (node in sorted) {
            val matchIdx = centers.indexOfFirst { abs(node.centerY - it) <= yTolerance }
            if (matchIdx >= 0) {
                buckets[matchIdx].add(node)
                centers[matchIdx] = buckets[matchIdx].map { it.centerY }.average().toInt()
            } else {
                buckets.add(mutableListOf(node))
                centers.add(node.centerY)
            }
        }

        return buckets.indices.map { idx ->
            val ordered = mergeAdjacentAmountTokens(buckets[idx].sortedBy { it.left })
            VisualRow(
                nodes = ordered,
                centerY = centers[idx],
                mergedText = ordered.joinToString(" ") { it.text.trim() }.trim(),
            )
        }.sortedBy { it.centerY }
    }

    /** 合并同一行内紧邻的 `¥` / `-` / `+` 与紧跟其后的数字节点，沿用数字框高度。 */
    private fun mergeAdjacentAmountTokens(row: List<PageTextNode>): List<PageTextNode> {
        if (row.size <= 1) return row
        val merged = mutableListOf<PageTextNode>()
        var i = 0
        while (i < row.size) {
            val curr = row[i]
            val currTrim = curr.text.trim()
            if (i + 1 < row.size && signOrCurrencyOnlyRegex.matches(currTrim)) {
                val next = row[i + 1]
                val nextTrim = next.text.trim()
                val gap = (next.left - curr.right).coerceAtLeast(0)
                if (rawNumberStartRegex.containsMatchIn(nextTrim) && gap <= maxOf(next.height, 64)) {
                    merged.add(
                        PageTextNode(
                            text = "$currTrim$nextTrim",
                            left = curr.left,
                            top = minOf(curr.top, next.top),
                            right = next.right,
                            bottom = maxOf(curr.bottom, next.bottom),
                            viewId = next.viewId ?: curr.viewId,
                            className = next.className ?: curr.className,
                        ),
                    )
                    i += 2
                    continue
                }
            }
            merged.add(curr)
            i += 1
        }
        return merged
    }

    private fun resolveSourceApp(packageName: String, flatText: String): String {
        SUPPORTED_PACKAGES[packageName]?.let { return it }
        return when {
            flatText.contains("微信支付") || flatText.contains("微信红包") ||
                flatText.contains("微信转账") || flatText.contains("转账-转给") ||
                flatText.contains("转账-来自") || flatText.contains("对方已收钱") ||
                flatText.contains("零钱通") || flatText.contains("存入零钱") -> "wechat"
            flatText.contains("支付宝") || flatText.contains("余额宝") ||
                flatText.contains("花呗") || flatText.contains("已全额退款") -> "alipay"
            flatText.contains("云闪付") -> "unionpay"
            flatText.contains("美团") -> "meituan"
            flatText.contains("京东") || flatText.contains("白条") -> "jd"
            flatText.contains("淘宝") || flatText.contains("天猫") -> "taobao"
            flatText.contains("拼多多") -> "pdd"
            flatText.contains("抖音") -> "douyin"
            else -> "other"
        }
    }

    private fun classifyPageKind(text: String, hasCompleted: Boolean): String? {
        if (!hasCompleted && pendingRejectMarkers.any { text.contains(it) }) return null
        return when {
            text.contains("退款成功") || text.contains("已全额退款") ||
                text.contains("退款到账") || text.contains("退款金额") -> "refund"
            text.contains("微信红包") || text.contains("个红包共") ||
                text.contains("红包金额") || text.contains("已存入零钱") -> "red_packet"
            text.contains("转账成功") || text.contains("已收款") ||
                text.contains("已收钱") || text.contains("转账-") ||
                text.contains("微信转账") || text.contains("转账-转给") ||
                text.contains("转账-来自") || text.contains("对方已收钱") ||
                text.contains("朋友已收钱") || text.contains("已转账") ||
                text.contains("零钱提现") || text.contains("转入零钱通") ||
                text.contains("余额宝收益") -> "transfer"
            text.contains("账单详情") || text.contains("交易详情") ||
                (text.contains("当前状态") && (
                    text.contains("支付时间") || text.contains("转账时间") ||
                        text.contains("收钱时间") || text.contains("收款时间") ||
                        text.contains("付款时间") || text.contains("支付方式") ||
                        text.contains("付款方式") || text.contains("交易单号") ||
                        text.contains("转账单号") || text.contains("商户单号") ||
                        text.contains("商户全称") || text.contains("收单机构")
                    )) ||
                ((text.contains("支付时间") || text.contains("交易时间") || text.contains("付款时间")) &&
                    (text.contains("支付方式") || text.contains("付款方式"))) ||
                (text.contains("付款方式") && (text.contains("商品说明") || text.contains("收款方全称"))) ||
                (text.contains("创建时间") && text.contains("订单号")) -> "bill_detail"
            text.contains("支付成功") || text.contains("付款成功") ||
                text.contains("交易成功") || text.contains("收款成功") ||
                text.contains("扣款成功") || text.contains("实付款") ||
                text.contains("实付") || text.contains("已支付") ||
                text.contains("下单成功") || text.contains("支付完成") -> "payment_result"
            else -> null
        }
    }

    /** 基于字框高度权重与优惠/余额语境过滤定位唯一主金额。 */
    private fun pickPrimaryAmount(rows: List<VisualRow>, fromOcr: Boolean): AmountCandidate? {
        val candidates = mutableListOf<AmountCandidate>()
        val rowCount = rows.size.coerceAtLeast(1)
        for ((rowIdx, row) in rows.withIndex()) {
            val rowIsNoise = amountNoiseMarkers.any { row.mergedText.contains(it) }
            for ((nodeIdx, node) in row.nodes.withIndex()) {
                val raw = node.text.trim()
                if (raw.contains(":") && raw.length > 12 && raw.contains("-")) continue
                if (amountNoiseMarkers.any { raw.contains(it) }) continue
                val leftNeighbor = if (nodeIdx > 0) row.nodes[nodeIdx - 1].text else ""
                if (rowIsNoise && !raw.startsWith("-") && !raw.startsWith("−") &&
                    !raw.startsWith("+") && !raw.contains("¥") && !raw.contains("￥")
                ) {
                    continue
                }
                if (amountNoiseMarkers.any { leftNeighbor.contains(it) }) continue

                val matches = numericTokenRegex.findAll(raw)
                for (m in matches) {
                    val tokenFull = m.value.trim()
                    val numStr = m.groupValues[1]
                    val normalized = AutoTextSanitizer.normalizeAmountCandidate(numStr, fromOcr = fromOcr)
                        ?: continue
                    val hasCurrency = tokenFull.contains("¥") || tokenFull.contains("￥") ||
                        raw.contains("RMB", ignoreCase = true) || raw.contains("CNY", ignoreCase = true) ||
                        raw.contains("元")
                    val hasNeg = tokenFull.startsWith("-") || tokenFull.startsWith("−") ||
                        tokenFull.startsWith("–") || tokenFull.startsWith("—") || tokenFull.startsWith("－")
                    val hasPos = tokenFull.startsWith("+")
                    val hasTwoDecimals = numStr.contains(".") && numStr.substringAfter(".").length == 2
                    val isIntegerOnly = !numStr.contains(".")
                    // 忽略无符号无货币且像是年份/尾号/时分片段的纯整数。
                    if (isIntegerOnly && !hasCurrency && !hasNeg && !hasPos) continue
                    val nearTopHalf = rowIdx <= (rowCount * 0.65).toInt()
                    val score = node.height * 10 +
                        (if (hasCurrency || hasNeg || hasPos) 120 else 0) +
                        (if (hasTwoDecimals) 40 else 0) +
                        (if (nearTopHalf) 30 else 0) -
                        (if (rowIsNoise) 180 else 0) -
                        (if (isIntegerOnly && !hasCurrency) 200 else 0)
                    candidates.add(AmountCandidate(normalized, hasPos, hasNeg, rowIdx, node, score))
                }
            }
        }
        return candidates.maxByOrNull { it.score }
    }

    private fun extractMerchant(rows: List<VisualRow>, primary: AmountCandidate): String? {
        val flatText = rows.joinToString(" ") { it.mergedText }
        wechatTransferTitleRegex.find(flatText)?.groupValues?.getOrNull(1)?.trim()?.let { peer ->
            val cleanPeer = peer.split(" ").firstOrNull()?.trim().orEmpty()
            if (cleanPeer.isNotEmpty()) return AutoTextSanitizer.sanitizeSnippet(cleanPeer, maxLen = 40)
        }
        findFieldValue(rows, merchantLabels)?.let { value ->
            val cleaned = AutoTextSanitizer.sanitizeSnippet(value, maxLen = 40)
            if (cleaned.isNotEmpty() && cleaned !in genericTitles && !isPureAmountText(cleaned)) {
                return cleaned
            }
        }
        // 回退：查看主金额紧邻上方或下方第一个非状态/非金额短标题。
        val probeOrder = listOf(primary.rowIndex - 1, primary.rowIndex - 2, primary.rowIndex + 1)
        for (idx in probeOrder) {
            if (idx !in rows.indices) continue
            val text = rows[idx].mergedText.trim()
            if (text.length in 2..32 && text !in genericTitles &&
                !isPureAmountText(text) && !text.contains("时间") &&
                !text.contains("单号") && !text.contains("支付方式") &&
                !text.contains("当前状态") && !text.contains("优惠")
            ) {
                return AutoTextSanitizer.sanitizeSnippet(text, maxLen = 40)
            }
        }
        return AutoTextSanitizer.extractMerchant(rows.joinToString(" ") { it.mergedText })
    }

    private fun extractPaymentMethod(rows: List<VisualRow>, flatText: String): String? {
        findFieldValue(rows, paymentMethodLabels)?.let { value ->
            val cleaned = AutoTextSanitizer.cleanPaymentMethodText(AutoTextSanitizer.sanitizeSnippet(value, maxLen = 36))
            if (cleaned.isNotEmpty()) return cleaned
        }
        return inlinePaymentRegex.find(flatText)?.value?.let { AutoTextSanitizer.cleanPaymentMethodText(it) }
    }

    private fun findFieldValue(rows: List<VisualRow>, labels: List<String>): String? {
        for ((rowIdx, row) in rows.withIndex()) {
            for (label in labels) {
                val matchedNodeIdx = row.nodes.indexOfFirst { it.text.contains(label) }
                if (matchedNodeIdx < 0) continue
                val matchedText = row.nodes[matchedNodeIdx].text.trim()
                val afterColon = matchedText.substringAfter(label).trimStart(':', '：', ' ')
                if (afterColon.isNotEmpty()) return afterColon
                if (matchedNodeIdx + 1 < row.nodes.size) {
                    val rightText = row.nodes.subList(matchedNodeIdx + 1, row.nodes.size)
                        .joinToString(" ") { it.text.trim() }.trim()
                    if (rightText.isNotEmpty()) return rightText
                }
                if (rowIdx + 1 < rows.size) {
                    val nextText = rows[rowIdx + 1].mergedText.trim()
                    if (nextText.isNotEmpty() && !timeLabels.any { nextText.contains(it) }) {
                        return nextText
                    }
                }
            }
        }
        return null
    }

    private fun extractOccurredAtMs(rows: List<VisualRow>, flatText: String, nowMs: Long): Long {
        val candidateText = findFieldValue(rows, timeLabels) ?: flatText
        val cal = Calendar.getInstance().apply { timeInMillis = nowMs }
        val currentYear = cal.get(Calendar.YEAR)
        val fullMatch = fullTimePatterns[0].find(candidateText)
        val parsedMs = if (fullMatch != null) {
            val y = fullMatch.groupValues[1]
            val m = fullMatch.groupValues[2].padStart(2, '0')
            val d = fullMatch.groupValues[3].padStart(2, '0')
            val hh = fullMatch.groupValues[4].padStart(2, '0')
            val mm = fullMatch.groupValues[5].padStart(2, '0')
            val ss = fullMatch.groupValues[6].ifEmpty { "00" }.padStart(2, '0')
            parseDateTimeSafe("$y-$m-$d $hh:$mm:$ss")
        } else {
            val mdMatch = fullTimePatterns[1].find(candidateText)
            if (mdMatch != null) {
                val m = mdMatch.groupValues[1].padStart(2, '0')
                val d = mdMatch.groupValues[2].padStart(2, '0')
                val hh = mdMatch.groupValues[3].padStart(2, '0')
                val mm = mdMatch.groupValues[4].padStart(2, '0')
                val ss = mdMatch.groupValues[5].ifEmpty { "00" }.padStart(2, '0')
                parseDateTimeSafe("$currentYear-$m-$d $hh:$mm:$ss")
            } else {
                null
            }
        }
        if (parsedMs == null) return nowMs
        // 超过当前时间 1 天以上的异常未来时间戳回退为当前时间。
        return if (parsedMs > nowMs + 86_400_000L) nowMs else parsedMs
    }

    private fun parseDateTimeSafe(value: String): Long? = try {
        SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.CHINA).apply {
            isLenient = false
        }.parse(value)?.time
    } catch (_: Exception) {
        null
    }

    private fun resolveDirection(pageKind: String, flatText: String, primary: AmountCandidate): String {
        if (pageKind == "refund") return "income"
        if (primary.hasPositiveSign) return "income"
        if (primary.hasNegativeSign) return "expense"
        // 先判定明确支出短语，避免「对方已收钱」误被「已收钱」判为收入。
        if (flatText.contains("对方已收钱") || flatText.contains("朋友已收钱") ||
            flatText.contains("对方已收款") || flatText.contains("转账-转给") ||
            flatText.contains("红包-发给") || flatText.contains("支付成功") ||
            flatText.contains("付款成功") || flatText.contains("扣款成功")
        ) {
            return "expense"
        }
        val cleanedForIncome = flatText
            .replace("对方已收钱", "")
            .replace("朋友已收钱", "")
            .replace("对方已收款", "")
            .replace("收款方", "")
        if (cleanedForIncome.contains("收款成功") || cleanedForIncome.contains("已收款") ||
            cleanedForIncome.contains("已收钱") || cleanedForIncome.contains("余额宝收益") ||
            cleanedForIncome.contains("红包-来自") || cleanedForIncome.contains("转账-来自") ||
            cleanedForIncome.contains("已存入零钱")
        ) {
            return "income"
        }
        return AutoTextSanitizer.detectDirection(flatText)
    }

    private fun buildDefaultNote(sourceApp: String, pageKind: String, merchant: String?): String {
        val label = sourceAppDisplayLabel(sourceApp)
        if (!merchant.isNullOrBlank()) return "$label · $merchant"
        return when (pageKind) {
            "refund" -> "$label · 退款"
            "red_packet" -> "$label · 红包"
            "transfer" -> "$label · 转账"
            else -> "$label · 自动识别"
        }
    }

    private fun isPureAmountText(text: String): Boolean =
        Regex("^[-+−]?\\s*[¥￥]?\\s*\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?\\s*元?$").matches(text)
}
