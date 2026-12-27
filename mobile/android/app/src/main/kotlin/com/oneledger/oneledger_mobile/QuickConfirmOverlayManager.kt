package com.oneledger.oneledger_mobile

import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView

/**
 * 轻量 1 秒确认悬浮条管理器。
 *
 * 无悬浮窗权限或缺少 WindowManager 时静默返回 false 不抛异常；
 * 使用 `FLAG_NOT_FOCUSABLE` 避免抢占前台输入焦点，12 秒无操作自动收起并回调 `ignore`。
 */
class QuickConfirmOverlayManager(private val appContext: Context) {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val windowManager =
        appContext.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
    private var activeView: View? = null
    private var autoDismissRunnable: Runnable? = null

    /** 校验权限与必填 `eventId`，在主线程挂载顶部悬浮条并启动 12 秒自动关闭计时器。 */
    fun show(payload: Map<*, *>): Boolean {
        if (windowManager == null) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            !Settings.canDrawOverlays(appContext)
        ) {
            return false
        }

        val eventId = payload["eventId"]?.toString().orEmpty()
        if (eventId.isEmpty()) return false
        val title = payload["title"]?.toString()?.ifEmpty { "检测到动账" } ?: "检测到动账"
        val merchant = payload["merchant"]?.toString().orEmpty()
        val amountText = payload["amountText"]?.toString()?.ifEmpty { "¥0.00" } ?: "¥0.00"
        val txType = payload["txType"]?.toString() ?: "expense"

        mainHandler.post {
            removeViewInternal()
            val view = buildBannerView(eventId, title, merchant, amountText, txType)
            val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }
            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                layoutType,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
                y = dp(42)
            }
            try {
                windowManager.addView(view, params)
                activeView = view
                val runnable = Runnable {
                    removeViewInternal()
                    emitOverlayAction(eventId, "ignore")
                }
                autoDismissRunnable = runnable
                mainHandler.postDelayed(runnable, AUTO_DISMISS_MS)
            } catch (_: Exception) {
                activeView = null
            }
        }
        return true
    }

    /** 安全移除当前悬浮条并取消自动关闭任务（可在任意线程调用）。 */
    fun hide() {
        mainHandler.post { removeViewInternal() }
    }

    private fun removeViewInternal() {
        autoDismissRunnable?.let { mainHandler.removeCallbacks(it) }
        autoDismissRunnable = null
        val view = activeView ?: return
        activeView = null
        try {
            windowManager?.removeView(view)
        } catch (_: Exception) {
            // 视图可能已被系统移除。
        }
    }

    /** 将用户操作（`confirm` / `ignore`）或超时关闭事件经 [AutoEventHub] 回传 Flutter。 */
    private fun emitOverlayAction(eventId: String, action: String) {
        AutoEventHub.emit(
            mapOf(
                "kind" to "overlay_action",
                "eventId" to eventId,
                "action" to action,
                "timestampMs" to System.currentTimeMillis(),
            ),
        )
    }

    /** 纯原生 View 构建深黑曜石风格待确认卡片，避免额外引入 Compose/XML 膨胀体积。 */
    private fun buildBannerView(
        eventId: String,
        title: String,
        merchant: String,
        amountText: String,
        txType: String,
    ): View {
        val wrapper = LinearLayout(appContext).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(dp(12), 0, dp(12), 0)
        }

        val card = LinearLayout(appContext).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(14), dp(12), dp(12), dp(12))
            elevation = dp(10).toFloat()
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(18).toFloat()
                setColor(Color.parseColor("#EB0F141A"))
                setStroke(dp(1), Color.parseColor("#664FC4CF"))
            }
        }

        val infoColumn = LinearLayout(appContext).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }

        val subtitle = if (merchant.isNotEmpty()) "$title · $merchant" else title
        val badgeView = TextView(appContext).apply {
            text = "OneLedger · 待确认"
            setTextColor(Color.parseColor("#4FC4CF"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            typeface = Typeface.DEFAULT_BOLD
            maxLines = 1
        }
        val titleView = TextView(appContext).apply {
            text = subtitle
            setTextColor(Color.parseColor("#F5F7FA"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        val amountView = TextView(appContext).apply {
            text = amountText
            setTextColor(
                if (txType == "income") Color.parseColor("#2DD4BF")
                else Color.parseColor("#FFFFFF"),
            )
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            typeface = Typeface.MONOSPACE
            setPadding(0, dp(2), 0, 0)
            maxLines = 1
        }
        infoColumn.addView(badgeView)
        infoColumn.addView(titleView)
        infoColumn.addView(amountView)

        val ignoreBtn = TextView(appContext).apply {
            text = "忽略"
            setTextColor(Color.parseColor("#CBD5E1"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            setPadding(dp(12), dp(8), dp(12), dp(8))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(12).toFloat()
                setColor(Color.parseColor("#22FFFFFF"))
            }
            setOnClickListener {
                removeViewInternal()
                emitOverlayAction(eventId, "ignore")
            }
        }

        val confirmBtn = TextView(appContext).apply {
            text = "1秒入账"
            setTextColor(Color.parseColor("#090A0D"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(14), dp(8), dp(14), dp(8))
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                marginStart = dp(8)
            }
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(12).toFloat()
                setColor(Color.parseColor("#4FC4CF"))
            }
            setOnClickListener {
                removeViewInternal()
                emitOverlayAction(eventId, "confirm")
            }
        }

        card.addView(infoColumn)
        card.addView(ignoreBtn)
        card.addView(confirmBtn)
        wrapper.addView(
            card,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ),
        )
        return wrapper
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            appContext.resources.displayMetrics,
        ).toInt()
    }

    companion object {
        private const val AUTO_DISMISS_MS = 12_000L
    }
}
