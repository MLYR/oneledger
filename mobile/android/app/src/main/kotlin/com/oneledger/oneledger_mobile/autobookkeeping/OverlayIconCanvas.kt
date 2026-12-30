package com.oneledger.oneledger_mobile.autobookkeeping

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.util.TypedValue
import android.view.View
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * 原生浮卡方向 C（精密圆线 + 单一焦点圆点）矢量渲染器。
 * 零外部依赖解析 `24×24` 绝对坐标 SVG 路径（M/L/H/V/Q/C/A/Z），彻底替代旧版 emoji 分类图标。
 */
object OverlayIconCanvas {

    /** 构建嵌入分类圆章内部的纯矢量图标视图。 */
    fun buildCategoryGlyphView(
        ctx: Context,
        iconKey: String?,
        name: String,
        txType: String,
        tintColor: Int,
        strokeWidthDp: Float = 1.9f,
    ): View {
        val resolved = OverlayIconRegistry.resolveCategoryIconKey(iconKey, name, txType)
        val spec = OverlayIconRegistry.categoryGlyphs[resolved]
            ?: OverlayIconRegistry.categoryGlyphs["coins"]!!
        return GlyphView(ctx, spec, tintColor, strokeWidthDp)
    }

    /** 构建账户渠道方向 C 纯矢量图标视图。 */
    fun buildAccountGlyphView(
        ctx: Context,
        accountType: String,
        tintColor: Int,
    ): View {
        val spec = OverlayIconRegistry.accountGlyphs[accountType]
            ?: OverlayIconRegistry.accountGlyphs["wallet"]!!
        return GlyphView(ctx, spec, tintColor, 1.9f)
    }

    private class GlyphView(
        ctx: Context,
        private val spec: OverlayIconRegistry.GlyphSpec,
        private val tint: Int,
        private val baseStroke: Float,
    ) : View(ctx) {
        private val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = tint
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = tint
            style = Paint.Style.FILL
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val iconSize = minOf(width, height).toFloat()
            if (iconSize <= 0f) return
            val s = iconSize / 24f
            val dx = (width - iconSize) / 2f
            val dy = (height - iconSize) / 2f
            strokePaint.strokeWidth = baseStroke * s
            canvas.save()
            canvas.translate(dx, dy)
            for (d in spec.strokes) {
                canvas.drawPath(parseSvgPath(d, s), strokePaint)
            }
            for (dot in spec.dots) {
                canvas.drawCircle(dot.cx * s, dot.cy * s, dot.r * s, fillPaint)
            }
            canvas.restore()
        }
    }

    private val tokenRegex = Regex("""[MLHVQCAZmlhvqcaz]|-?\d*\.?\d+(?:[eE][-+]?\d+)?""")

    internal fun parseSvgPath(d: String, scale: Float): Path {
        val path = Path()
        val tokens = tokenRegex.findAll(d).map { it.value }.toList()
        var i = 0
        var cmd = ""
        var cx = 0.0
        var cy = 0.0
        var sx = 0.0
        var sy = 0.0

        fun isCmd(t: String) = t.length == 1 && t[0] in "MLHVQCAZmlhvqcaz"
        fun next() = tokens[i++].toDouble()

        while (i < tokens.size) {
            if (isCmd(tokens[i])) cmd = tokens[i++]
            when (cmd) {
                "M" -> {
                    cx = next(); cy = next(); sx = cx; sy = cy
                    path.moveTo((cx * scale).toFloat(), (cy * scale).toFloat())
                    cmd = "L"
                }
                "L" -> {
                    cx = next(); cy = next()
                    path.lineTo((cx * scale).toFloat(), (cy * scale).toFloat())
                }
                "H" -> {
                    cx = next()
                    path.lineTo((cx * scale).toFloat(), (cy * scale).toFloat())
                }
                "V" -> {
                    cy = next()
                    path.lineTo((cx * scale).toFloat(), (cy * scale).toFloat())
                }
                "Q" -> {
                    val qx = next(); val qy = next()
                    cx = next(); cy = next()
                    path.quadTo(
                        (qx * scale).toFloat(), (qy * scale).toFloat(),
                        (cx * scale).toFloat(), (cy * scale).toFloat(),
                    )
                }
                "C" -> {
                    val x1 = next(); val y1 = next()
                    val x2 = next(); val y2 = next()
                    cx = next(); cy = next()
                    path.cubicTo(
                        (x1 * scale).toFloat(), (y1 * scale).toFloat(),
                        (x2 * scale).toFloat(), (y2 * scale).toFloat(),
                        (cx * scale).toFloat(), (cy * scale).toFloat(),
                    )
                }
                "A" -> {
                    val rx = next(); val ry = next()
                    next() // x-axis rotation（当前全套 24×24 图形均为 0° 正交椭圆弧）
                    val largeArc = next() != 0.0
                    val sweep = next() != 0.0
                    val tx = next(); val ty = next()
                    appendArc(path, cx * scale, cy * scale, tx * scale, ty * scale, rx * scale, ry * scale, largeArc, sweep)
                    cx = tx; cy = ty
                }
                "Z", "z" -> {
                    path.close()
                    cx = sx; cy = sy
                    cmd = ""
                }
                else -> i++
            }
        }
        return path
    }

    /** SVG 椭圆弧端点参数化 → 中心参数化并追加至 Android [Path]。 */
    private fun appendArc(
        path: Path,
        x1: Double, y1: Double,
        x2: Double, y2: Double,
        rawRx: Double, rawRy: Double,
        largeArc: Boolean, sweep: Boolean,
    ) {
        if (x1 == x2 && y1 == y2) return
        var rx = abs(rawRx)
        var ry = abs(rawRy)
        if (rx == 0.0 || ry == 0.0) {
            path.lineTo(x2.toFloat(), y2.toFloat())
            return
        }
        val dx2 = (x1 - x2) / 2.0
        val dy2 = (y1 - y2) / 2.0
        val lambda = (dx2 * dx2) / (rx * rx) + (dy2 * dy2) / (ry * ry)
        if (lambda > 1.0) {
            val s = sqrt(lambda)
            rx *= s; ry *= s
        }
        val rx2 = rx * rx
        val ry2 = ry * ry
        val num = max(0.0, rx2 * ry2 - rx2 * dy2 * dy2 - ry2 * dx2 * dx2)
        val den = rx2 * dy2 * dy2 + ry2 * dx2 * dx2
        val coef = (if (largeArc == sweep) -1.0 else 1.0) * if (den == 0.0) 0.0 else sqrt(num / den)
        val cxp = coef * (rx * dy2 / ry)
        val cyp = coef * (-ry * dx2 / rx)
        val cx = cxp + (x1 + x2) / 2.0
        val cy = cyp + (y1 + y2) / 2.0

        val ux = (dx2 - cxp) / rx
        val uy = (dy2 - cyp) / ry
        val vx = (-dx2 - cxp) / rx
        val vy = (-dy2 - cyp) / ry

        fun angle(ax: Double, ay: Double, bx: Double, by: Double): Double {
            val dot = ax * bx + ay * by
            val len = sqrt((ax * ax + ay * ay) * (bx * bx + by * by))
            val deg = Math.toDegrees(acos((dot / max(len, 1e-9)).coerceIn(-1.0, 1.0)))
            return if (ax * by - ay * bx < 0) -deg else deg
        }

        val startDeg = angle(1.0, 0.0, ux, uy)
        var sweepDeg = angle(ux, uy, vx, vy)
        if (!sweep && sweepDeg > 0) sweepDeg -= 360.0
        if (sweep && sweepDeg < 0) sweepDeg += 360.0

        val oval = RectF((cx - rx).toFloat(), (cy - ry).toFloat(), (cx + rx).toFloat(), (cy + ry).toFloat())
        path.arcTo(oval, startDeg.toFloat(), sweepDeg.toFloat(), false)
    }

    internal fun dpToPx(ctx: Context, value: Float): Int =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value, ctx.resources.displayMetrics).toInt()
}
