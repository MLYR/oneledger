package com.oneledger.oneledger_mobile.autobookkeeping

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import com.google.mlkit.common.sdkinternal.MlKitContext
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * 端侧离线 ML Kit 中文 OCR 识别封装。
 *
 * 内置中文模型，无 GMS 手机亦可 100% 离线运行；
 * 1. 首次创建识别器前显式调用 [MlKitContext.initializeIfNeeded] 兜底防上下文未初始化；
 * 2. 自动把 `HARDWARE` 位图转为软件 `ARGB_8888` 并等比缩放至长边 `1600px` 控内存；
 * 3. 文件解码置于单线程后台执行器执行，回调统一切回主线程。
 */
object MlKitOcrRecognizer {
    private const val MAX_LONG_SIDE = 1600

    private val mainHandler = Handler(Looper.getMainLooper())
    private val decodeExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "OneLedger-OcrDecode").apply { isDaemon = true }
    }

    @Volatile
    private var recognizerInstance: TextRecognizer? = null

    /** 获取或懒初始化离线中文 OCR 客户端（防御性确保 `MlKitContext` 已就绪）。 */
    private fun getOrCreateRecognizer(context: Context): TextRecognizer {
        recognizerInstance?.let { return it }
        synchronized(this) {
            recognizerInstance?.let { return it }
            val appContext = context.applicationContext
            try {
                MlKitContext.initializeIfNeeded(appContext)
            } catch (_: Throwable) {
                // 正常情况下由 MlKitInitProvider 完成初始化，此处仅做兜底。
            }
            return TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build()).also {
                recognizerInstance = it
            }
        }
    }

    /** 识别内存 [Bitmap] 并回调带几何坐标的行节点列表（不回收调用方传入的原始 [bitmap]）。 */
    fun recognizeBitmap(
        context: Context,
        bitmap: Bitmap,
        onResult: (List<PageTextNode>) -> Unit,
        onError: (String) -> Unit,
    ) {
        val appContext = context.applicationContext
        val softwareBitmap = if (bitmap.config == Bitmap.Config.HARDWARE) {
            bitmap.copy(Bitmap.Config.ARGB_8888, false)
                ?: run {
                    mainHandler.post { onError("硬件位图转换软件位图失败") }
                    return
                }
        } else {
            bitmap
        }
        val shouldRecycleSoftware = softwareBitmap !== bitmap

        val origW = softwareBitmap.width
        val origH = softwareBitmap.height
        val longSide = max(origW, origH)
        val scale = if (longSide > MAX_LONG_SIDE) MAX_LONG_SIDE.toFloat() / longSide.toFloat() else 1f
        val workingBitmap = if (scale < 1f) {
            Bitmap.createScaledBitmap(
                softwareBitmap,
                (origW * scale).roundToInt().coerceAtLeast(1),
                (origH * scale).roundToInt().coerceAtLeast(1),
                true,
            )
        } else {
            softwareBitmap
        }
        val shouldRecycleWorking = workingBitmap !== softwareBitmap

        fun releaseTempBitmaps() {
            if (shouldRecycleWorking && !workingBitmap.isRecycled) workingBitmap.recycle()
            if (shouldRecycleSoftware && !softwareBitmap.isRecycled) softwareBitmap.recycle()
        }

        try {
            val recognizer = getOrCreateRecognizer(appContext)
            val image = InputImage.fromBitmap(workingBitmap, 0)
            recognizer.process(image)
                .addOnSuccessListener { visionText ->
                    val inv = if (scale < 1f) 1f / scale else 1f
                    val nodes = mutableListOf<PageTextNode>()
                    for (block in visionText.textBlocks) {
                        for (line in block.lines) {
                            val txt = line.text.trim()
                            val box = line.boundingBox ?: continue
                            if (txt.isEmpty()) continue
                            nodes.add(
                                PageTextNode(
                                    text = txt,
                                    left = (box.left * inv).roundToInt(),
                                    top = (box.top * inv).roundToInt(),
                                    right = (box.right * inv).roundToInt(),
                                    bottom = (box.bottom * inv).roundToInt(),
                                ),
                            )
                        }
                    }
                    releaseTempBitmaps()
                    mainHandler.post { onResult(nodes) }
                }
                .addOnFailureListener { err ->
                    releaseTempBitmaps()
                    val msg = err.message ?: "离线 OCR 识别失败"
                    mainHandler.post { onError(msg) }
                }
        } catch (t: Throwable) {
            releaseTempBitmaps()
            val msg = t.message ?: "初始化离线 OCR 引擎失败"
            mainHandler.post { onError(msg) }
        }
    }

    /** 在后台线程按 `inSampleSize` 安全解码本地截图文件并执行离线 OCR，回调统一在主线程触发。 */
    fun recognizeFilePath(
        context: Context,
        path: String,
        onResult: (List<PageTextNode>) -> Unit,
        onError: (String) -> Unit,
    ) {
        val appContext = context.applicationContext
        decodeExecutor.execute {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
                mainHandler.post { onError("无法读取图片文件") }
                return@execute
            }
            var sampleSize = 1
            while (max(bounds.outWidth / sampleSize, bounds.outHeight / sampleSize) > MAX_LONG_SIDE * 2) {
                sampleSize *= 2
            }
            val opts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
            val bitmap = BitmapFactory.decodeFile(path, opts)
            if (bitmap == null) {
                mainHandler.post { onError("解码图片失败") }
                return@execute
            }
            recognizeBitmap(
                context = appContext,
                bitmap = bitmap,
                onResult = { nodes ->
                    if (!bitmap.isRecycled) bitmap.recycle()
                    onResult(nodes)
                },
                onError = { msg ->
                    if (!bitmap.isRecycled) bitmap.recycle()
                    onError(msg)
                },
            )
        }
    }
}
