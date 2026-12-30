package com.oneledger.oneledger_mobile

import android.accessibilityservice.AccessibilityService
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import com.oneledger.oneledger_mobile.autobookkeeping.AutoBookkeepingPipeline
import com.oneledger.oneledger_mobile.autobookkeeping.AutoConfirmNotificationReceiver
import com.oneledger.oneledger_mobile.autobookkeeping.AutoTextSanitizer
import com.oneledger.oneledger_mobile.autobookkeeping.BottomConfirmSheetBuilder
import com.oneledger.oneledger_mobile.autobookkeeping.MatchedAutoDraft
import com.oneledger.oneledger_mobile.autobookkeeping.NativeAutoStore
import java.lang.ref.WeakReference

/**
 * 进程级增强型底部确认面板管理器（单例，不随 MainActivity 销毁）。
 *
 * 三级展示降级：
 * 1. 已授 `SYSTEM_ALERT_WINDOW` → `TYPE_APPLICATION_OVERLAY`；
 * 2. 无悬浮窗但无障碍活跃 → 借由活跃 `AccessibilityService` 上下文挂 `TYPE_ACCESSIBILITY_OVERLAY`；
 * 3. 均不可用 → 发送带「1秒入账 / 忽略」快捷按钮的高优通知。
 */
object QuickConfirmOverlayManager {
    private const val NOTIF_CHANNEL_ID = "oneledger_auto_confirm"
    private const val NOTIF_BASE_ID = 5300
    private const val DEFAULT_DISMISS_SEC = 30

    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile
    var isShowing: Boolean = false
        private set

    private var activeWindowManager: WindowManager? = null
    private var activeView: View? = null
    private var autoDismissRunnable: Runnable? = null

    /** 按三级降级策略展示底部确认面板。 */
    fun show(
        context: Context,
        draft: MatchedAutoDraft,
        accessibilityServiceRef: WeakReference<AccessibilityService>? = null,
    ): Boolean {
        val appContext = context.applicationContext
        val config = NativeAutoStore.getConfig(appContext)
        val snapshot = NativeAutoStore.getSnapshot(appContext)
        val overlayTheme = NativeAutoStore.getOverlayTheme(appContext)

        val useAppOverlay = Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(appContext)
        val accService = accessibilityServiceRef?.get() ?: OneLedgerAccessibilityService.activeServiceRef?.get()
        val useAccOverlay = !useAppOverlay && accService != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1

        if (!useAppOverlay && !useAccOverlay) {
            postActionableNotification(appContext, draft)
            return false
        }

        mainHandler.post {
            removeViewInternal()
            val targetCtx: Context = if (useAppOverlay) appContext else accService!!
            val wm = targetCtx.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
            if (wm == null) {
                postActionableNotification(appContext, draft)
                return@post
            }
            val layoutType = when {
                useAppOverlay && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O ->
                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                useAppOverlay -> {
                    @Suppress("DEPRECATION")
                    WindowManager.LayoutParams.TYPE_PHONE
                }
                else -> WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
            }
            // 默认允许窗口获取焦点以便单击备注/金额直接输入，同时禁止弹出时自动拉起输入法。
            @Suppress("DEPRECATION")
            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.MATCH_PARENT,
                layoutType,
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.BOTTOM
                softInputMode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN or
                        WindowManager.LayoutParams.SOFT_INPUT_ADJUST_NOTHING
                } else {
                    WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN or
                        WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
                }
            }

            val bottomInset = resolveNavBarHeightPx(targetCtx)
            val view = BottomConfirmSheetBuilder.build(
                uiCtx = targetCtx,
                initialDraft = draft,
                accounts = snapshot.accounts,
                categories = snapshot.categories,
                overlayTheme = overlayTheme,
                bottomInsetPx = bottomInset,
                callbacks = object : BottomConfirmSheetBuilder.Callbacks {
                    override fun onSave(draft: MatchedAutoDraft) {
                        removeViewInternal()
                        AutoBookkeepingPipeline.commitDraft(appContext, draft)
                    }

                    override fun onCancel(draft: MatchedAutoDraft) {
                        removeViewInternal()
                        AutoBookkeepingPipeline.ignoreDraft(appContext, draft)
                    }

                    override fun onUserInteracted() {
                        cancelAutoDismiss()
                    }
                },
            )
            try {
                wm.addView(view, params)
                activeWindowManager = wm
                activeView = view
                isShowing = true
                scheduleAutoDismiss(appContext, draft, maxOf(config.autoDismissSec, DEFAULT_DISMISS_SEC))
            } catch (_: Exception) {
                removeViewInternal()
                postActionableNotification(appContext, draft)
            }
        }
        return true
    }

    /** 兼容旧版模拟调用的入口。 */
    fun showLegacyMap(context: Context, payload: Map<*, *>): Boolean {
        val eventId = payload["eventId"]?.toString().orEmpty()
        if (eventId.isEmpty()) return false
        val rawAmt = payload["amountText"]?.toString().orEmpty()
        val draft = MatchedAutoDraft(
            eventId = eventId,
            idempotencyKey = java.util.UUID.randomUUID().toString(),
            ruleId = "legacy_overlay",
            ruleName = "快捷确认",
            txType = payload["txType"]?.toString() ?: "expense",
            amount = AutoTextSanitizer.normalizeAmountCandidate(rawAmt) ?: "0.00",
            merchant = payload["merchant"]?.toString()?.ifBlank { null },
            paymentMethod = null,
            note = payload["note"]?.toString().orEmpty().ifBlank { payload["title"]?.toString().orEmpty() },
            sourceApp = "wechat",
            sourceAppLabel = payload["title"]?.toString().orEmpty().ifBlank { "动账识别" },
            channel = "simulation",
            action = "confirm_overlay",
            accountId = null,
            accountName = null,
            categoryId = null,
            categoryName = null,
            occurredAtMs = System.currentTimeMillis(),
            source = "auto_wechat",
            isPossibleDuplicate = false,
            duplicateHint = null,
            rawSnippet = payload["note"]?.toString().orEmpty(),
            title = payload["title"]?.toString().orEmpty().ifBlank { "检测到动账" },
        )
        return show(context, draft, OneLedgerAccessibilityService.activeServiceRef)
    }

    /** 安全移除当前确认面板（线程安全）。 */
    fun hide() {
        mainHandler.post { removeViewInternal() }
    }

    private fun scheduleAutoDismiss(appContext: Context, draft: MatchedAutoDraft, seconds: Int) {
        autoDismissRunnable?.let { mainHandler.removeCallbacks(it) }
        val r = Runnable {
            removeViewInternal()
            AutoBookkeepingPipeline.ignoreDraft(appContext, draft)
        }
        autoDismissRunnable = r
        mainHandler.postDelayed(r, seconds.coerceIn(15, 90) * 1000L)
    }

    private fun cancelAutoDismiss() {
        autoDismissRunnable?.let { mainHandler.removeCallbacks(it) }
        autoDismissRunnable = null
    }

    private fun removeViewInternal() {
        cancelAutoDismiss()
        val view = activeView
        val wm = activeWindowManager
        activeView = null
        activeWindowManager = null
        isShowing = false
        if (view != null && wm != null) {
            try {
                wm.removeView(view)
            } catch (_: Exception) {
            }
        }
    }

    private fun resolveNavBarHeightPx(ctx: Context): Int {
        val resId = ctx.resources.getIdentifier("navigation_bar_height", "dimen", "android")
        return if (resId > 0) ctx.resources.getDimensionPixelSize(resId) else 0
    }

    /** 兜底降级通知：无悬浮窗且无无障碍覆盖权限时推送可操作通知。 */
    private fun postActionableNotification(appContext: Context, draft: MatchedAutoDraft) {
        val mgr = appContext.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && mgr.getNotificationChannel(NOTIF_CHANNEL_ID) == null) {
            mgr.createNotificationChannel(
                NotificationChannel(
                    NOTIF_CHANNEL_ID,
                    appContext.getString(R.string.auto_confirm_channel_name),
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            )
        }
        val notifId = NOTIF_BASE_ID + (draft.eventId.hashCode() and 0x3FF)
        val encoded = NativeAutoStore.encodeDraftJson(draft)
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

        val confirmPi = PendingIntent.getBroadcast(
            appContext, notifId * 2,
            Intent(appContext, AutoConfirmNotificationReceiver::class.java).apply {
                action = AutoConfirmNotificationReceiver.ACTION_CONFIRM
                putExtra(AutoConfirmNotificationReceiver.EXTRA_DRAFT_JSON, encoded)
                putExtra(AutoConfirmNotificationReceiver.EXTRA_NOTIF_ID, notifId)
            },
            flags,
        )
        val ignorePi = PendingIntent.getBroadcast(
            appContext, notifId * 2 + 1,
            Intent(appContext, AutoConfirmNotificationReceiver::class.java).apply {
                action = AutoConfirmNotificationReceiver.ACTION_IGNORE
                putExtra(AutoConfirmNotificationReceiver.EXTRA_DRAFT_JSON, encoded)
                putExtra(AutoConfirmNotificationReceiver.EXTRA_NOTIF_ID, notifId)
            },
            flags,
        )
        NativeAutoStore.savePendingEditDraft(appContext, draft)
        val openPi = PendingIntent.getActivity(
            appContext, notifId * 2 + 2,
            Intent(appContext, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                putExtra(AutoBookkeepingPipeline.EXTRA_AUTO_EDIT_DRAFT, true)
            },
            flags,
        )

        val amountStr = AutoTextSanitizer.formatCurrencyDisplay(draft.amount)
        val titlePrefix = if (draft.isPossibleDuplicate) "[疑似重复] " else ""
        val notif = NotificationCompat.Builder(appContext, NOTIF_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_splash_logo)
            .setContentTitle("$titlePrefix${draft.sourceAppLabel} $amountStr")
            .setContentText("${draft.note} · ${draft.accountName ?: "默认账户"} / ${draft.categoryName ?: "待分类"}")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(openPi)
            .addAction(0, "1秒入账", confirmPi)
            .addAction(0, "忽略", ignorePi)
            .build()
        try {
            mgr.notify(notifId, notif)
        } catch (_: SecurityException) {
        }
    }
}
