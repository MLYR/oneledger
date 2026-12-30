package com.oneledger.oneledger_mobile.autobookkeeping

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import com.oneledger.oneledger_mobile.MainActivity
import com.oneledger.oneledger_mobile.QuickConfirmOverlayManager
import java.lang.ref.WeakReference

/**
 * 原生双链路自动记账统一编排管线。
 *
 * 无障碍、通知栏与截屏 OCR 三条入口解析出的 [ParsedBillCandidate] 均汇总至此，
 * 依次完成总开关校验、双层跨通道去重、智能账户/分类推导、诊断日志记录、浮卡弹出或双轨落库。
 */
object AutoBookkeepingPipeline {
    const val EXTRA_AUTO_EDIT_DRAFT = "com.oneledger.extra.AUTO_EDIT_DRAFT"

    val dedup = CrossChannelDedup()
    private val mainHandler = Handler(Looper.getMainLooper())

    /** 处理一条已解析成功的候选动账单（线程安全）。 */
    fun handleParsedCandidate(
        context: Context,
        candidate: ParsedBillCandidate,
        accessibilityServiceRef: WeakReference<AccessibilityService>? = null,
    ): MatchedAutoDraft? {
        val appContext = context.applicationContext
        val config = NativeAutoStore.getConfig(appContext)
        if (!config.masterEnabled) {
            recordDiagnostic(appContext, candidate.channel, candidate.sourceApp, "skipped", "disabled", "总开关已关闭")
            return null
        }

        val snapshot = NativeAutoStore.getSnapshot(appContext)
        val dedupResult = dedup.evaluate(candidate, snapshot.recentTransactions)
        if (dedupResult is CrossChannelDedup.DedupResult.Suppress) {
            recordDiagnostic(appContext, candidate.channel, candidate.sourceApp, "dedup", dedupResult.reason, dedupResult.detail)
            return null
        }

        val draft = NativeSmartMatcher.match(candidate, snapshot, config, dedupResult)
        if (draft == null) {
            recordDiagnostic(
                appContext,
                candidate.channel,
                candidate.sourceApp,
                "unmatched",
                "no_rule_match",
                "${candidate.sourceAppLabel} ${AutoTextSanitizer.formatCurrencyDisplay(candidate.amount)} 未命中规则",
            )
            return null
        }

        dedup.markEmitted(candidate)
        val outcomeTag = if (draft.isPossibleDuplicate) "matched_dup" else "matched"
        recordDiagnostic(
            appContext,
            candidate.channel,
            candidate.sourceApp,
            outcomeTag,
            draft.ruleName,
            "${AutoTextSanitizer.formatCurrencyDisplay(draft.amount)} → ${draft.accountName ?: "未定账户"} / ${draft.categoryName ?: "待选分类"}",
        )

        when (draft.action) {
            "silent_auto_save" -> {
                NativeAutoStore.upsertHistory(appContext, draft, "committing", "命中白名单，正在入账")
                commitDraft(appContext, draft, fromSilent = true)
            }
            "record_only" -> {
                NativeAutoStore.upsertHistory(appContext, draft, "record_only", "命中规则「${draft.ruleName}」（仅记录）")
                AutoEventHub.emit(mapOf("kind" to "history_updated"))
            }
            else -> {
                val msg = if (draft.isPossibleDuplicate) {
                    draft.duplicateHint ?: "疑似重复，等待确认"
                } else {
                    "命中「${draft.ruleName}」，等待确认"
                }
                NativeAutoStore.upsertHistory(appContext, draft, "pending_confirm", msg)
                AutoEventHub.emit(mapOf("kind" to "history_updated"))
                QuickConfirmOverlayManager.show(appContext, draft, accessibilityServiceRef)
            }
        }
        return draft
    }

    /** 双轨确认入账：Flutter 在线实时投递，进程已杀则原子入原生待同步队列并 Toast 提示。 */
    fun commitDraft(context: Context, draft: MatchedAutoDraft, fromSilent: Boolean = false) {
        val appContext = context.applicationContext
        NativeAutoStore.learnMerchantCategory(
            appContext,
            draft.merchant,
            draft.categoryId,
            draft.categoryName,
            draft.txType,
        )
        NativeAutoStore.learnPaymentMethodAccount(
            appContext,
            draft.paymentMethod,
            draft.accountId,
            draft.accountName,
        )
        dedup.markCommitted(draft)

        if (AutoEventHub.hasActiveSink()) {
            NativeAutoStore.upsertHistory(appContext, draft, "committing", if (fromSilent) "白名单实时入账中" else "已确认，实时入账中")
            AutoEventHub.emit(
                mapOf(
                    "kind" to "confirmed_draft",
                    "draft" to draft.toWireMap(),
                ),
            )
            if (fromSilent) {
                showToast(appContext, "OneLedger 自动记账 ${AutoTextSanitizer.formatCurrencyDisplay(draft.amount)}")
            }
        } else {
            NativeAutoStore.enqueueConfirmed(appContext, draft)
            NativeAutoStore.upsertHistory(appContext, draft, "queued_native", "已本地暂存，打开 App 自动入账")
            showToast(appContext, "OneLedger 已暂存 ${AutoTextSanitizer.formatCurrencyDisplay(draft.amount)}，打开 App 自动入账")
        }
    }

    /** 忽略当前待确认草稿并更新捕获历史。 */
    fun ignoreDraft(context: Context, draft: MatchedAutoDraft) {
        val appContext = context.applicationContext
        NativeAutoStore.upsertHistory(appContext, draft, "ignored", "已忽略本次捕获")
        AutoEventHub.emit(mapOf("kind" to "history_updated"))
    }

    /** 点击浮卡「详情」后暂存预填草稿并拉起 OneLedger 主界面直开记一笔抽屉。 */
    fun openDraftInApp(context: Context, draft: MatchedAutoDraft) {
        val appContext = context.applicationContext
        NativeAutoStore.savePendingEditDraft(appContext, draft)
        val intent = Intent(appContext, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(EXTRA_AUTO_EDIT_DRAFT, true)
        }
        try {
            appContext.startActivity(intent)
        } catch (_: Exception) {
            showToast(appContext, "无法拉起 OneLedger，请手动打开")
        }
    }

    /** 写入脱敏诊断轨迹并通知活跃 Flutter 端刷新。 */
    fun recordDiagnostic(
        context: Context,
        channel: String,
        sourceApp: String,
        outcome: String,
        reason: String,
        detail: String,
    ) {
        val entry = AutoDiagnosticEntry(
            timestampMs = System.currentTimeMillis(),
            channel = channel,
            sourceApp = sourceApp,
            outcome = outcome,
            reason = reason,
            detail = detail,
        )
        NativeAutoStore.appendDiagnostic(context, entry)
        AutoEventHub.emit(mapOf("kind" to "diagnostics_updated"))
    }

    private fun showToast(context: Context, text: String) {
        mainHandler.post {
            Toast.makeText(context, text, Toast.LENGTH_SHORT).show()
        }
    }
}
