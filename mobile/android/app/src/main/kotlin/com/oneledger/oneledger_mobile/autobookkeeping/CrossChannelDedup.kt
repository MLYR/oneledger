package com.oneledger.oneledger_mobile.autobookkeeping

import kotlin.math.abs

/**
 * 双层跨通道去重器（纯 Kotlin，线程安全）。
 *
 * 1. 页面驻留防重：无障碍停留在同一支付结果页/账单详情页时不重复弹窗；
 * 2. 跨通道 `±120s` 近邻去重：
 *    - 20s 内同方向同金额自动硬抑制（防电商页 + 微信结果页 + 通知栏三连弹）；
 *    - 20s~120s 内或命中近 30 天已入账历史流水 → 放行但标注「疑似重复」，交由用户确认且禁用静默直写。
 */
class CrossChannelDedup {

    /** 去重评估结果。 */
    sealed class DedupResult {
        data object Allow : DedupResult()
        data class AllowWithWarning(val hint: String) : DedupResult()
        data class Suppress(val reason: String, val detail: String) : DedupResult()
    }

    private data class CaptureRecord(
        val channel: String,
        val txType: String,
        val amount: String,
        val occurredAtMs: Long,
        val capturedAtMs: Long,
    )

    private val lock = Any()
    private val recentCaptures = mutableListOf<CaptureRecord>()
    private var lastAccPageSignature: String? = null
    private var lastAccPackage: String? = null
    private var lastAccTimestampMs: Long = 0L

    /** 切换前台应用或离开交易页时调用，清除旧页面驻留签名。 */
    fun notifyPackageChanged(packageName: String) {
        synchronized(lock) {
            if (packageName != lastAccPackage) {
                lastAccPackage = packageName
                lastAccPageSignature = null
            }
        }
    }

    /** 评估当前候选动账单是否允许弹出或入账。 */
    fun evaluate(
        candidate: ParsedBillCandidate,
        recentTransactions: List<RecentTxDigest>,
        nowMs: Long = System.currentTimeMillis(),
    ): DedupResult {
        synchronized(lock) {
            pruneLocked(nowMs)

            // 1. 无障碍同一页面驻留防重（30 分钟内同一签名未切走页面不重复弹）。
            if (candidate.channel == "accessibility") {
                if (candidate.pageSignature == lastAccPageSignature &&
                    nowMs - lastAccTimestampMs < PAGE_STAY_TTL_MS
                ) {
                    return DedupResult.Suppress(
                        reason = "page_unchanged",
                        detail = "停留在同一动账页面，避免重复弹出",
                    )
                }
            }

            // 2. 跨通道 20s 硬抑制 / 20s~120s 疑似重复告警。
            for (prev in recentCaptures) {
                if (prev.txType != candidate.txType || prev.amount != candidate.amount) continue
                val captureGap = abs(nowMs - prev.capturedAtMs)
                val txGap = abs(candidate.occurredAtMs - prev.occurredAtMs)
                if (captureGap <= HARD_SUPPRESS_MS && txGap <= SOFT_DUP_WINDOW_MS) {
                    return DedupResult.Suppress(
                        reason = "cross_channel_20s",
                        detail = "20 秒内已由${channelDisplayLabel(prev.channel)}捕获同金额${if (candidate.txType == "income") "收入" else "支出"}",
                    )
                }
                if (txGap <= SOFT_DUP_WINDOW_MS) {
                    return DedupResult.AllowWithWarning("疑似与 2 分钟内已捕获账单重复")
                }
            }

            // 3. 历史已入账账单 `±120s` 查重（翻看刚记过的账单详情页时提醒而非吞掉）。
            val historyDup = recentTransactions.firstOrNull { tx ->
                tx.txType == candidate.txType &&
                    tx.amount == candidate.amount &&
                    abs(tx.occurredAtMs - candidate.occurredAtMs) <= SOFT_DUP_WINDOW_MS
            }
            if (historyDup != null) {
                return DedupResult.AllowWithWarning("疑似与已入账账单重复")
            }

            return DedupResult.Allow
        }
    }

    /** 记录本次已投递给浮卡或已确认入账的事件，更新页面驻留签名与滑窗。 */
    fun markEmitted(candidate: ParsedBillCandidate, nowMs: Long = System.currentTimeMillis()) {
        synchronized(lock) {
            pruneLocked(nowMs)
            if (candidate.channel == "accessibility") {
                lastAccPackage = candidate.packageName
                lastAccPageSignature = candidate.pageSignature
                lastAccTimestampMs = nowMs
            }
            recentCaptures.add(
                CaptureRecord(
                    channel = candidate.channel,
                    txType = candidate.txType,
                    amount = candidate.amount,
                    occurredAtMs = candidate.occurredAtMs,
                    capturedAtMs = nowMs,
                ),
            )
            while (recentCaptures.size > MAX_RECENT_CAPTURES) {
                recentCaptures.removeAt(0)
            }
        }
    }

    /** 仅用于用户手动确认入账后再次巩固去重滑窗。 */
    fun markCommitted(draft: MatchedAutoDraft, nowMs: Long = System.currentTimeMillis()) {
        synchronized(lock) {
            pruneLocked(nowMs)
            recentCaptures.add(
                CaptureRecord(
                    channel = draft.channel,
                    txType = draft.txType,
                    amount = draft.amount,
                    occurredAtMs = draft.occurredAtMs,
                    capturedAtMs = nowMs,
                ),
            )
            while (recentCaptures.size > MAX_RECENT_CAPTURES) {
                recentCaptures.removeAt(0)
            }
        }
    }

    /** 清空全部内存状态（仅供测试或重置调用）。 */
    fun reset() {
        synchronized(lock) {
            recentCaptures.clear()
            lastAccPageSignature = null
            lastAccPackage = null
            lastAccTimestampMs = 0L
        }
    }

    private fun pruneLocked(nowMs: Long) {
        recentCaptures.removeAll { nowMs - it.capturedAtMs > WINDOW_RETENTION_MS }
    }

    companion object {
        const val HARD_SUPPRESS_MS = 20_000L
        const val SOFT_DUP_WINDOW_MS = 120_000L
        private const val PAGE_STAY_TTL_MS = 30 * 60_000L
        private const val WINDOW_RETENTION_MS = 10 * 60_000L
        private const val MAX_RECENT_CAPTURES = 40
    }
}
