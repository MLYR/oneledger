package com.oneledger.oneledger_mobile.autobookkeeping

import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.TextView
import kotlin.math.abs

/**
 * 可选边缘悬浮触发球服务（默认关闭，需 `SYSTEM_ALERT_WINDOW` 权限）。
 *
 * 支持拖动吸附至屏幕左右边缘；单击先隐藏自身 220ms 后发起单次截屏离线 OCR，完成后恢复显示；
 * 长按可快捷关闭并同步更新配置开关。
 */
class FloatingCaptureBallService : Service() {

    private val mainHandler = Handler(Looper.getMainLooper())
    private var windowManager: WindowManager? = null
    private var ballView: View? = null
    private var params: WindowManager.LayoutParams? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            stopSelf()
            return
        }
        windowManager = getSystemService(Context.WINDOW_SERVICE) as? WindowManager
        instance = this
        isRunning = true
        attachBall()
    }

    override fun onDestroy() {
        detachBall()
        isRunning = false
        if (instance === this) instance = null
        super.onDestroy()
    }

    private fun attachBall() {
        val wm = windowManager ?: return
        val size = dp(44)
        val view = TextView(this).apply {
            text = "记"
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#4FC4CF"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.DEFAULT_BOLD
            elevation = dp(8).toFloat()
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#DD0F141A"))
                setStroke(dp(1), Color.parseColor("#AA4FC4CF"))
            }
        }

        val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val screenW = resources.displayMetrics.widthPixels
        val lp = WindowManager.LayoutParams(
            size,
            size,
            layoutType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = screenW - size - dp(8)
            y = (resources.displayMetrics.heightPixels * 0.42f).toInt()
        }

        var downX = 0f
        var downY = 0f
        var startX = 0
        var startY = 0
        var moved = false
        var longPressed = false
        val longPressRunnable = Runnable {
            longPressed = true
            val cfg = NativeAutoStore.getConfig(applicationContext).copy(floatingBallEnabled = false)
            NativeAutoStore.saveConfig(applicationContext, cfg)
            stopSelf()
        }

        view.setOnTouchListener { v, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX
                    downY = event.rawY
                    startX = lp.x
                    startY = lp.y
                    moved = false
                    longPressed = false
                    mainHandler.postDelayed(longPressRunnable, 750L)
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - downX).toInt()
                    val dy = (event.rawY - downY).toInt()
                    if (abs(dx) > dp(6) || abs(dy) > dp(6)) {
                        moved = true
                        mainHandler.removeCallbacks(longPressRunnable)
                    }
                    lp.x = (startX + dx).coerceIn(0, screenW - size)
                    lp.y = (startY + dy).coerceIn(dp(48), resources.displayMetrics.heightPixels - size - dp(48))
                    try {
                        wm.updateViewLayout(v, lp)
                    } catch (_: Exception) {
                    }
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    mainHandler.removeCallbacks(longPressRunnable)
                    if (longPressed) return@setOnTouchListener true
                    if (!moved && event.actionMasked == MotionEvent.ACTION_UP) {
                        v.visibility = View.GONE
                        mainHandler.postDelayed({
                            startActivity(ScreenCaptureActivity.createIntent(this))
                        }, 220L)
                    } else {
                        // 松手自动吸附屏幕左右边缘。
                        lp.x = if (lp.x + size / 2 < screenW / 2) dp(8) else screenW - size - dp(8)
                        try {
                            wm.updateViewLayout(v, lp)
                        } catch (_: Exception) {
                        }
                    }
                    true
                }
                else -> false
            }
        }

        try {
            wm.addView(view, lp)
            ballView = view
            params = lp
        } catch (_: Exception) {
            stopSelf()
        }
    }

    private fun detachBall() {
        val view = ballView ?: return
        ballView = null
        try {
            windowManager?.removeView(view)
        } catch (_: Exception) {
        }
    }

    private fun showBall() {
        mainHandler.post { ballView?.visibility = View.VISIBLE }
    }

    private fun dp(value: Int): Int = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP,
        value.toFloat(),
        resources.displayMetrics,
    ).toInt()

    companion object {
        @Volatile
        var isRunning: Boolean = false
        private var instance: FloatingCaptureBallService? = null

        /** 截屏完成或取消后恢复悬浮球可见性。 */
        fun restoreVisibility() {
            instance?.showBall()
        }

        /** 按开关状态安全启停悬浮球服务。 */
        fun syncEnabled(context: Context, enabled: Boolean): Boolean {
            if (!enabled) {
                context.stopService(Intent(context, FloatingCaptureBallService::class.java))
                return false
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(context)) {
                return false
            }
            return try {
                context.startService(Intent(context, FloatingCaptureBallService::class.java))
                true
            } catch (_: Exception) {
                false
            }
        }
    }
}
