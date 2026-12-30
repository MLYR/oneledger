package com.oneledger.oneledger_mobile.autobookkeeping

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.DisplayMetrics
import android.view.WindowManager
import android.widget.Toast
import androidx.core.app.NotificationCompat
import com.oneledger.oneledger_mobile.OneLedgerAccessibilityService
import com.oneledger.oneledger_mobile.R
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 前台截屏离线 OCR 服务。
 *
 * 严格遵循 Android 14+ 时序约束：
 * 1. `onStartCommand` 内立即以 `FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION` 调用 `startForeground`；
 * 2. 创建 `VirtualDisplay` 前先注册 `MediaProjection.Callback`；
 * 3. 等待 500ms 让通知栏/授权对话框完全收起后再抓取单帧 `Bitmap`，即刻释放全部投影资源并 `stopSelf()`；
 * 4. 附 16 秒超时兜底防泄漏。
 */
class ScreenCaptureService : Service() {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val captured = AtomicBoolean(false)
    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null
    private var timeoutRunnable: Runnable? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        NativeAutoStore.init(applicationContext)
        startCaptureForeground()

        val resultCode = intent?.getIntExtra(EXTRA_RESULT_CODE, Activity.RESULT_CANCELED)
            ?: Activity.RESULT_CANCELED
        val resultData = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent?.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent?.getParcelableExtra(EXTRA_RESULT_DATA)
        }

        if (resultCode != Activity.RESULT_OK || resultData == null) {
            finishAndStop("未获得截屏授权")
            return START_NOT_STICKY
        }

        if (mediaProjection != null) {
            return START_NOT_STICKY
        }

        val mgr = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as? MediaProjectionManager
        val projection = mgr?.getMediaProjection(resultCode, resultData)
        if (projection == null) {
            finishAndStop("无法启动屏幕采集")
            return START_NOT_STICKY
        }
        mediaProjection = projection
        projection.registerCallback(
            object : MediaProjection.Callback() {
                override fun onStop() {
                    mainHandler.post { cleanupProjection() }
                }
            },
            mainHandler,
        )

        val timeout = Runnable { finishAndStop("截屏识别超时，请重试") }
        timeoutRunnable = timeout
        mainHandler.postDelayed(timeout, CAPTURE_TIMEOUT_MS)

        // 延迟 500ms 等待下拉通知栏与系统授权弹窗完全收起。
        mainHandler.postDelayed({ startSingleFrameCapture(projection) }, SETTLE_DELAY_MS)
        return START_NOT_STICKY
    }

    private fun startSingleFrameCapture(projection: MediaProjection) {
        if (captured.get()) return
        val metrics = resolveDisplayMetrics()
        val width = metrics.widthPixels.coerceAtLeast(1)
        val height = metrics.heightPixels.coerceAtLeast(1)
        val density = metrics.densityDpi.coerceAtLeast(160)

        val reader = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 2)
        imageReader = reader
        reader.setOnImageAvailableListener({ r ->
            if (captured.get()) return@setOnImageAvailableListener
            val image = try {
                r.acquireLatestImage()
            } catch (_: Exception) {
                null
            } ?: return@setOnImageAvailableListener

            if (!captured.compareAndSet(false, true)) {
                image.close()
                return@setOnImageAvailableListener
            }

            val bitmap = try {
                imageToBitmap(image, width, height)
            } finally {
                image.close()
            }
            cleanupProjection()
            FloatingCaptureBallService.restoreVisibility()

            if (bitmap == null) {
                finishAndStop("截取屏幕画面失败")
                return@setOnImageAvailableListener
            }
            runOfflineOcr(bitmap)
        }, mainHandler)

        virtualDisplay = projection.createVirtualDisplay(
            "OneLedger-OcrCapture",
            width,
            height,
            density,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            reader.surface,
            null,
            mainHandler,
        )
    }

    private fun runOfflineOcr(bitmap: Bitmap) {
        MlKitOcrRecognizer.recognizeBitmap(
            context = applicationContext,
            bitmap = bitmap,
            onResult = { nodes ->
                if (!bitmap.isRecycled) bitmap.recycle()
                val config = NativeAutoStore.getConfig(applicationContext)
                when (val outcome = PaymentPageParser.parse(nodes, channel = "ocr", recognizeBillDetail = config.recognizeBillDetail)) {
                    is ParseOutcome.Matched -> {
                        val draft = AutoBookkeepingPipeline.handleParsedCandidate(
                            applicationContext,
                            outcome.candidate,
                            OneLedgerAccessibilityService.activeServiceRef,
                        )
                        if (draft == null) {
                            Toast.makeText(applicationContext, "已过滤或未命中自动记账规则", Toast.LENGTH_SHORT).show()
                        }
                    }
                    is ParseOutcome.Skipped -> {
                        AutoBookkeepingPipeline.recordDiagnostic(
                            applicationContext,
                            "ocr",
                            "other",
                            "skipped",
                            outcome.reason,
                            outcome.detail.ifEmpty { "当前截图未识别到账单" },
                        )
                        Toast.makeText(applicationContext, "未识别到账单：${outcome.detail}", Toast.LENGTH_SHORT).show()
                    }
                }
                stopSelfSafe()
            },
            onError = { err ->
                if (!bitmap.isRecycled) bitmap.recycle()
                AutoBookkeepingPipeline.recordDiagnostic(applicationContext, "ocr", "other", "error", "ocr_failed", err)
                finishAndStop("离线 OCR 识别失败")
            },
        )
    }

    private fun imageToBitmap(image: android.media.Image, width: Int, height: Int): Bitmap? {
        return try {
            val plane = image.planes[0]
            val buffer = plane.buffer
            val pixelStride = plane.pixelStride
            val rowStride = plane.rowStride
            val rowPadding = rowStride - pixelStride * width
            val fullWidth = width + rowPadding / pixelStride
            val raw = Bitmap.createBitmap(fullWidth, height, Bitmap.Config.ARGB_8888)
            raw.copyPixelsFromBuffer(buffer)
            if (rowPadding == 0) {
                raw
            } else {
                val cropped = Bitmap.createBitmap(raw, 0, 0, width, height)
                raw.recycle()
                cropped
            }
        } catch (_: Exception) {
            null
        }
    }

    @Suppress("DEPRECATION")
    private fun resolveDisplayMetrics(): DisplayMetrics {
        val metrics = DisplayMetrics()
        val wm = getSystemService(Context.WINDOW_SERVICE) as? WindowManager
        wm?.defaultDisplay?.getRealMetrics(metrics)
        if (metrics.widthPixels <= 0) {
            metrics.setTo(resources.displayMetrics)
        }
        return metrics
    }

    private fun startCaptureForeground() {
        val channelId = CHANNEL_ID
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            if (mgr != null && mgr.getNotificationChannel(channelId) == null) {
                mgr.createNotificationChannel(
                    NotificationChannel(
                        channelId,
                        getString(R.string.fgs_capture_channel_name),
                        NotificationManager.IMPORTANCE_LOW,
                    ),
                )
            }
        }
        val notif: Notification = NotificationCompat.Builder(this, channelId)
            .setSmallIcon(R.drawable.ic_splash_logo)
            .setContentTitle("OneLedger 正在识别当前屏幕")
            .setContentText("端侧离线 OCR 解析后自动关闭")
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTIF_ID, notif)
        }
    }

    private fun cleanupProjection() {
        timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        timeoutRunnable = null
        try {
            virtualDisplay?.release()
        } catch (_: Exception) {
        }
        virtualDisplay = null
        try {
            imageReader?.close()
        } catch (_: Exception) {
        }
        imageReader = null
        try {
            mediaProjection?.stop()
        } catch (_: Exception) {
        }
        mediaProjection = null
    }

    private fun finishAndStop(toast: String) {
        FloatingCaptureBallService.restoreVisibility()
        Toast.makeText(applicationContext, toast, Toast.LENGTH_SHORT).show()
        stopSelfSafe()
    }

    private fun stopSelfSafe() {
        cleanupProjection()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        cleanupProjection()
        FloatingCaptureBallService.restoreVisibility()
        super.onDestroy()
    }

    companion object {
        const val EXTRA_RESULT_CODE = "result_code"
        const val EXTRA_RESULT_DATA = "result_data"
        private const val CHANNEL_ID = "oneledger_screen_capture"
        private const val NOTIF_ID = 5201
        private const val SETTLE_DELAY_MS = 500L
        private const val CAPTURE_TIMEOUT_MS = 16_000L
    }
}
