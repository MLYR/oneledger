package com.oneledger.oneledger_mobile.autobookkeeping

/**
 * 统一的页面文本几何节点（纯 Kotlin，无 Android Framework 依赖）。
 *
 * 无障碍节点树与离线 OCR 行框均转换为此结构，共用同一套几何模板解析器。
 */
data class PageTextNode(
    val text: String,
    val left: Int,
    val top: Int,
    val right: Int,
    val bottom: Int,
    val viewId: String? = null,
    val className: String? = null,
) {
    /** 节点像素宽度（最小为 0）。 */
    val width: Int get() = (right - left).coerceAtLeast(0)

    /** 节点像素高度（最小为 0）。 */
    val height: Int get() = (bottom - top).coerceAtLeast(0)

    /** 节点水平中心坐标。 */
    val centerX: Int get() = (left + right) / 2

    /** 节点垂直中心坐标。 */
    val centerY: Int get() = (top + bottom) / 2
}

/** 模板解析器输出的候选动账单（金额以两位小数十进制字符串存储，严禁 double）。 */
data class ParsedBillCandidate(
    val channel: String,
    val sourceApp: String,
    val packageName: String,
    val pageKind: String,
    val txType: String,
    val amount: String,
    val merchant: String?,
    val paymentMethod: String?,
    val note: String?,
    val occurredAtMs: Long,
    val rawSnippet: String,
    val isBillDetailPage: Boolean,
    val pageSignature: String,
) {
    /** 生成中文来源简称，用于浮卡徽标与默认备注。 */
    val sourceAppLabel: String
        get() = sourceAppDisplayLabel(sourceApp)
}

/** 模板解析结果密封类型：命中候选单或附带可诊断原因的跳过。 */
sealed class ParseOutcome {
    data class Matched(val candidate: ParsedBillCandidate) : ParseOutcome()
    data class Skipped(val reason: String, val detail: String = "") : ParseOutcome()
}

/** 匹配规则并完成账户/分类推导后的待确认或待入账草稿。 */
data class MatchedAutoDraft(
    val eventId: String,
    val idempotencyKey: String,
    val ruleId: String,
    val ruleName: String,
    val txType: String,
    val amount: String,
    val merchant: String?,
    val paymentMethod: String?,
    val note: String,
    val sourceApp: String,
    val sourceAppLabel: String,
    val channel: String,
    val action: String,
    val accountId: String?,
    val accountName: String?,
    val categoryId: String?,
    val categoryName: String?,
    val occurredAtMs: Long,
    val source: String,
    val isPossibleDuplicate: Boolean,
    val duplicateHint: String?,
    val rawSnippet: String,
    val title: String,
) {
    /** 转换为跨端 MethodChannel/EventChannel 传输映射（兼容旧字段命名）。 */
    fun toWireMap(): Map<String, Any?> = mapOf(
        "id" to eventId,
        "eventId" to eventId,
        "idempotencyKey" to idempotencyKey,
        "ruleId" to ruleId,
        "ruleName" to ruleName,
        "txType" to txType,
        "txTypeHint" to txType,
        "amount" to amount,
        "amountHint" to amount,
        "merchant" to merchant,
        "merchantHint" to merchant,
        "paymentMethod" to paymentMethod,
        "note" to note,
        "sourceApp" to sourceApp,
        "sourceAppLabel" to sourceAppLabel,
        "channel" to channel,
        "action" to action,
        "accountId" to accountId,
        "accountName" to accountName,
        "categoryId" to categoryId,
        "categoryName" to categoryName,
        "occurredAtMs" to occurredAtMs,
        "timestampMs" to occurredAtMs,
        "source" to source,
        "isPossibleDuplicate" to isPossibleDuplicate,
        "duplicateHint" to duplicateHint,
        "rawText" to rawSnippet,
        "title" to title,
    )
}

/** 活跃账户精简快照（由 Flutter 同步至原生存储）。 */
data class AccountSnapshot(
    val id: String,
    val name: String,
    val accountType: String,
    val currency: String = "CNY",
    val currentBalance: String = "0.00",
)

/** 分类树扁平化节点快照（`displayName` 如 `餐饮美食 / 咖啡`）。 */
data class CategorySnapshot(
    val id: String,
    val parentId: String?,
    val name: String,
    val displayName: String,
    val flowType: String,
    val txCount: Int = 0,
    val icon: String? = null,
)

/** 原生底部确认面板单套主题配色 Token（ARGB 整型，与软件内 OpticalThemeData 同源）。 */
data class OverlayPaletteTokens(
    val surface: Int,
    val surfaceRaised: Int,
    val surfaceFloating: Int,
    val primary: Int,
    val primaryContainer: Int,
    val onPrimary: Int,
    val primaryOnSurface: Int,
    val text: Int,
    val textDim: Int,
    val rimBorder: Int,
    val income: Int,
    val warning: Int,
)

/** 由 Flutter 实时同步至原生的亮暗双套主题快照。 */
data class OverlayThemeSnapshot(
    val themeMode: String = "system",
    val cornerRadiusDp: Int = 18,
    val privacyMode: Boolean = false,
    val light: OverlayPaletteTokens? = null,
    val dark: OverlayPaletteTokens? = null,
)

/** 本地规则快照（与 Dart 端 `AutoRule` JSON 契约一致）。 */
data class RuleSnapshot(
    val ruleId: String,
    val name: String,
    val channelFilter: String,
    val sourceAppFilter: String,
    val keywords: List<String>,
    val excludeKeywords: List<String>,
    val txType: String,
    val action: String,
    val enabled: Boolean,
    val maxAmount: String?,
    val defaultAccountId: String?,
    val defaultCategoryId: String?,
    val defaultCategoryName: String?,
    val noteTemplate: String?,
)

/** 历史商户到分类的学习映射项。 */
data class MerchantCategoryEntry(
    val categoryId: String,
    val categoryName: String,
    val flowType: String,
    val updatedAtMs: Long = 0L,
)

/** 历史支付方式到账户的学习映射项（如 `建设银行储蓄卡(4732) -> acc_ccb`）。 */
data class PaymentMethodAccountEntry(
    val accountId: String,
    val accountName: String,
    val updatedAtMs: Long = 0L,
)

/** 近期已入账流水摘要（仅用于 `±120s` 重复账单提醒）。 */
data class RecentTxDigest(
    val txType: String,
    val amount: String,
    val occurredAtMs: Long,
    val note: String = "",
)

/** 原生自动记账全局配置状态。 */
data class AutoConfigState(
    val masterEnabled: Boolean = true,
    val recognizeBillDetail: Boolean = true,
    val floatingBallEnabled: Boolean = false,
    val defaultAccountId: String? = null,
    val autoDismissSec: Int = 15,
) {
    /** 转换为跨端传输 Map。 */
    fun toWireMap(): Map<String, Any?> = mapOf(
        "masterEnabled" to masterEnabled,
        "recognizeBillDetail" to recognizeBillDetail,
        "floatingBallEnabled" to floatingBallEnabled,
        "defaultAccountId" to defaultAccountId,
        "autoDismissSec" to autoDismissSec,
    )
}

/** 脱敏诊断日志记录（用于真机定位拦截、未匹配与去重原因）。 */
data class AutoDiagnosticEntry(
    val timestampMs: Long,
    val channel: String,
    val sourceApp: String,
    val outcome: String,
    val reason: String,
    val detail: String,
) {
    /** 转换为跨端传输 Map。 */
    fun toWireMap(): Map<String, Any?> = mapOf(
        "timestampMs" to timestampMs,
        "channel" to channel,
        "sourceApp" to sourceApp,
        "outcome" to outcome,
        "reason" to reason,
        "detail" to detail,
    )
}

/** 原生捕获历史条目（独立持久化最近 50 条供页面回显）。 */
data class CaptureHistoryItem(
    val draft: MatchedAutoDraft,
    val status: String,
    val message: String,
    val handledAtMs: Long,
)

/** Flutter 同步到本地的完整匹配快照集合。 */
data class CatalogSnapshot(
    val accounts: List<AccountSnapshot> = emptyList(),
    val categories: List<CategorySnapshot> = emptyList(),
    val rules: List<RuleSnapshot> = emptyList(),
    val merchantCategoryMap: Map<String, MerchantCategoryEntry> = emptyMap(),
    val paymentMethodAccountMap: Map<String, PaymentMethodAccountEntry> = emptyMap(),
    val recentTransactions: List<RecentTxDigest> = emptyList(),
)

/** 统一来源应用中文展示名映射。 */
fun sourceAppDisplayLabel(sourceApp: String): String = when (sourceApp) {
    "wechat" -> "微信支付"
    "alipay" -> "支付宝"
    "unionpay" -> "云闪付"
    "bank" -> "银行通知"
    "meituan" -> "美团"
    "jd" -> "京东"
    "taobao" -> "淘宝/天猫"
    "pdd" -> "拼多多"
    "douyin" -> "抖音"
    else -> if (sourceApp.isBlank()) "其他来源" else sourceApp
}

/** 统一通道中文展示名映射。 */
fun channelDisplayLabel(channel: String): String = when (channel) {
    "accessibility" -> "无障碍"
    "notification" -> "通知栏"
    "ocr" -> "截屏 OCR"
    "simulation" -> "模拟捕获"
    else -> channel
}

/** 统一后端 `source` 字段值映射。 */
fun sourceCodeForApp(sourceApp: String, channel: String): String {
    if (channel == "ocr" && (sourceApp == "other" || sourceApp.isBlank())) {
        return "auto_ocr"
    }
    return when (sourceApp) {
        "wechat" -> "auto_wechat"
        "alipay" -> "auto_alipay"
        "unionpay" -> "auto_unionpay"
        "bank" -> "auto_bank"
        else -> if (channel == "ocr") "auto_ocr" else "auto_rule"
    }
}
