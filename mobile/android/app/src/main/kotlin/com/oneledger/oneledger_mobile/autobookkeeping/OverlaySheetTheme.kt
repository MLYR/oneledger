package com.oneledger.oneledger_mobile.autobookkeeping

import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.drawable.GradientDrawable
import android.util.TypedValue
import android.view.View

/**
 * 原生底部确认面板的视觉主题 Token、两级分类纯函数与渠道/分类矢量徽标辅助工具。
 *
 * 与 Flutter 端 `OpticalThemeData`、`AccountChannelBadge` 与 `CategoryIconBadge` 保持一致。
 */
object OverlaySheetTheme {

    /** 面板运行时解析后的完整配色与圆角快照。 */
    data class SheetPalette(
        val isDark: Boolean,
        val cornerRadiusDp: Int,
        val privacyMode: Boolean,
        val scrim: Int,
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
        val incomeSoft: Int,
        val warnBg: Int,
        val warnText: Int,
        val danger: Int,
        val cancelBg: Int,
    )

    /** 判定原生浮卡最终生效的深色模式（优先遵循软件内设置而非盲从系统）。 */
    fun resolveEffectiveDark(themeMode: String?, systemIsDark: Boolean): Boolean =
        when (themeMode?.trim()?.lowercase()) {
            "dark" -> true
            "light" -> false
            else -> systemIsDark
        }

    /** 按软件内主题快照解析配色；无快照时回退 OneLedger 默认瓷白薄荷 / 深黑曜石。 */
    fun resolveOverlayPalette(ctx: Context, snapshot: OverlayThemeSnapshot?): SheetPalette {
        val systemIsDark = (ctx.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val isDark = resolveEffectiveDark(snapshot?.themeMode, systemIsDark)
        val cornerRadiusDp = (snapshot?.cornerRadiusDp ?: 18).coerceIn(8, 24)
        val privacyMode = snapshot?.privacyMode ?: false
        val tokens = if (isDark) snapshot?.dark else snapshot?.light

        if (tokens != null) {
            // 强制浮卡表面不透明，防止底层微信/支付宝文字透出干扰核对。
            val opaqueSurface = forceOpaque(tokens.surface)
            val opaqueRaised = forceOpaque(tokens.surfaceRaised)
            val opaqueFloating = forceOpaque(tokens.surfaceFloating)
            val income = forceOpaque(tokens.income)
            val warning = forceOpaque(tokens.warning)
            return SheetPalette(
                isDark = isDark,
                cornerRadiusDp = cornerRadiusDp,
                privacyMode = privacyMode,
                scrim = if (isDark) Color.parseColor("#8C000000") else Color.parseColor("#66000000"),
                surface = opaqueSurface,
                surfaceRaised = opaqueRaised,
                surfaceFloating = opaqueFloating,
                primary = forceOpaque(tokens.primary),
                primaryContainer = forceOpaque(tokens.primaryContainer),
                onPrimary = forceOpaque(tokens.onPrimary),
                primaryOnSurface = forceOpaque(tokens.primaryOnSurface),
                text = forceOpaque(tokens.text),
                textDim = forceOpaque(tokens.textDim),
                rimBorder = tokens.rimBorder,
                income = income,
                incomeSoft = withAlpha(income, if (isDark) 42 else 30),
                warnBg = withAlpha(warning, if (isDark) 46 else 32),
                warnText = warning,
                danger = if (isDark) Color.parseColor("#FFFFB4AB") else Color.parseColor("#FFB91C1C"),
                cancelBg = opaqueRaised,
            )
        }

        return if (isDark) {
            val income = Color.parseColor("#FF2DD4BF")
            val warn = Color.parseColor("#FFFBBF24")
            SheetPalette(
                isDark = true,
                cornerRadiusDp = cornerRadiusDp,
                privacyMode = privacyMode,
                scrim = Color.parseColor("#8C000000"),
                surface = Color.parseColor("#FF121720"),
                surfaceRaised = Color.parseColor("#FF1B2230"),
                surfaceFloating = Color.parseColor("#FF202838"),
                primary = Color.parseColor("#FF4FC4CF"),
                primaryContainer = Color.parseColor("#FF1A3A42"),
                onPrimary = Color.parseColor("#FF090A0D"),
                primaryOnSurface = Color.parseColor("#FF6AD6E0"),
                text = Color.parseColor("#FFF8FAFC"),
                textDim = Color.parseColor("#FF94A3B8"),
                rimBorder = Color.parseColor("#26FFFFFF"),
                income = income,
                incomeSoft = withAlpha(income, 42),
                warnBg = withAlpha(warn, 46),
                warnText = warn,
                danger = Color.parseColor("#FFFFB4AB"),
                cancelBg = Color.parseColor("#FF1B2230"),
            )
        } else {
            val income = Color.parseColor("#FF0D9488")
            val warn = Color.parseColor("#FFB45309")
            SheetPalette(
                isDark = false,
                cornerRadiusDp = cornerRadiusDp,
                privacyMode = privacyMode,
                scrim = Color.parseColor("#66000000"),
                surface = Color.parseColor("#FFFBF8F8"),
                surfaceRaised = Color.parseColor("#FFFFFFFF"),
                surfaceFloating = Color.parseColor("#FFFFFFFF"),
                primary = Color.parseColor("#FF2CA9B5"),
                primaryContainer = Color.parseColor("#FFDDF3F5"),
                onPrimary = Color.parseColor("#FFFFFFFF"),
                primaryOnSurface = Color.parseColor("#FF0E7490"),
                text = Color.parseColor("#FF111827"),
                textDim = Color.parseColor("#FF64748B"),
                rimBorder = Color.parseColor("#1A111827"),
                income = income,
                incomeSoft = withAlpha(income, 30),
                warnBg = withAlpha(warn, 32),
                warnText = warn,
                danger = Color.parseColor("#FFB91C1C"),
                cancelBg = Color.parseColor("#FFEDE8E8"),
            )
        }
    }

    /** 过滤出指定收支方向的一级分类（按使用频次降序）。 */
    fun resolveRootCategories(
        categories: List<CategorySnapshot>,
        flowType: String,
    ): List<CategorySnapshot> = categories
        .filter { it.flowType == flowType && it.parentId.isNullOrBlank() }
        .sortedByDescending { it.txCount }

    /** 过滤出指定一级分类下的二级子类（按使用频次降序）。 */
    fun resolveChildCategories(
        categories: List<CategorySnapshot>,
        flowType: String,
        parentId: String,
    ): List<CategorySnapshot> = categories
        .filter { it.flowType == flowType && it.parentId == parentId }
        .sortedByDescending { it.txCount }

    /** 按 ID 查找分类快照。 */
    fun findCategoryById(
        categories: List<CategorySnapshot>,
        categoryId: String?,
    ): CategorySnapshot? {
        if (categoryId.isNullOrBlank()) return null
        return categories.firstOrNull { it.id == categoryId }
    }

    /** 账户类型中文短标签（对齐 Flutter `AccountOption.typeLabel`）。 */
    fun accountTypeLabel(accountType: String): String = when (accountType) {
        "cash" -> "现金"
        "bank" -> "银行卡"
        "alipay" -> "支付宝"
        "wechat" -> "微信"
        "credit_card" -> "信用卡"
        "brokerage_cash" -> "券商资金"
        "exchange_cash" -> "交易所"
        else -> accountType
    }

    /** 账户渠道矢量图标着色（对齐 Flutter `accountChannelAccent`）。 */
    fun accountChannelAccent(accountType: String, p: SheetPalette): Int = when (accountType) {
        "alipay" -> if (p.isDark) Color.parseColor("#FF72DCE6") else Color.parseColor("#FF0E7490")
        "wechat" -> if (p.isDark) Color.parseColor("#FF4ADE80") else Color.parseColor("#FF15803D")
        "bank" -> p.primaryOnSurface
        "cash" -> p.warnText
        "brokerage_cash" -> if (p.isDark) Color.parseColor("#FF72DCE6") else Color.parseColor("#FF0F6F78")
        "exchange_cash" -> if (p.isDark) Color.parseColor("#FFC49BFF") else Color.parseColor("#FF6D28D9")
        "credit_card" -> p.warnText
        else -> p.primaryOnSurface
    }

    /** 构建与 Flutter `AccountChannelBadge` 同源的方向 C 账户渠道圆角矢量徽标视图。 */
    fun buildAccountChannelBadgeView(
        ctx: Context,
        accountType: String,
        p: SheetPalette,
        sizeDp: Int = 34,
    ): View {
        val tone = accountChannelAccent(accountType, p)
        return android.widget.FrameLayout(ctx).apply {
            val px = dp(ctx, sizeDp)
            layoutParams = android.widget.LinearLayout.LayoutParams(px, px)
            background = pillRect(
                ctx,
                bg = withAlpha(tone, if (p.isDark) 42 else 28),
                stroke = withAlpha(tone, if (p.isDark) 78 else 56),
                radiusDp = 11,
                strokeDp = 0.8f,
            )
            val iconPx = (px * 0.56f).toInt().coerceAtLeast(1)
            addView(
                OverlayIconCanvas.buildAccountGlyphView(ctx, accountType, tone),
                android.widget.FrameLayout.LayoutParams(iconPx, iconPx, android.view.Gravity.CENTER),
            )
        }
    }

    /** 分类图标柔色语义（覆盖全部 50 枚方向 C 键位，与 Flutter `categoryAccentColor` 对齐）。 */
    fun categoryToneColor(iconKey: String?, txType: String, p: SheetPalette): Int {
        if (txType == "income") return p.income
        val dark = p.isDark
        return when ((iconKey ?: "").trim().lowercase()) {
            "fork-spoon", "breakfast", "dining", "coffee", "groceries", "fruit", "feast" ->
                Color.parseColor(if (dark) "#FFFBBF77" else "#FFC2590A")
            "subway", "bus", "car", "fuel", "plane" ->
                Color.parseColor(if (dark) "#FF72DCE6" else "#FF0E7490")
            "shopping", "daily", "shirt", "smartphone", "smoke", "snack" ->
                Color.parseColor(if (dark) "#FFC49BFF" else "#FF7C3AED")
            "home", "rent", "utilities", "telecom", "haircut" ->
                Color.parseColor(if (dark) "#FF6EE7B7" else "#FF0F766E")
            "game-ps", "media", "travel", "sport", "esports", "paw" ->
                Color.parseColor(if (dark) "#FFF9A8D4" else "#FFBE185D")
            "hospital", "medicine", "insurance" ->
                Color.parseColor(if (dark) "#FFFCA5A5" else "#FFDC2626")
            "book-open", "course", "software" ->
                Color.parseColor(if (dark) "#FF93C5FD" else "#FF1D4ED8")
            "gift", "red-packet", "treat" ->
                Color.parseColor(if (dark) "#FFFDE047" else "#FFB45309")
            "wallet", "briefcase", "chart-line", "salary", "bonus", "freelance",
            "creator", "dividend", "fund-yield", "interest", "refund" -> p.income
            else -> p.primaryOnSurface
        }
    }

    /** 分类符号（优先按后端 `icon` 键映射，缺失回退名称关键词）。 */
    fun categoryGlyphText(iconKey: String?, name: String): String {
        val fromKey = when ((iconKey ?: "").trim().lowercase()) {
            "fork-spoon" -> "🍚"
            "coffee" -> "☕"
            "subway" -> "🚇"
            "car" -> "🚗"
            "plane" -> "✈️"
            "shopping" -> "🛍"
            "shirt" -> "👕"
            "home" -> "🏠"
            "game-ps" -> "🎮"
            "paw" -> "🐾"
            "hospital" -> "💊"
            "book-open" -> "📚"
            "smartphone" -> "📱"
            "gift" -> "🎁"
            "wallet" -> "💰"
            "briefcase" -> "💼"
            "chart-line" -> "📈"
            "coins" -> "🪙"
            else -> null
        }
        if (fromKey != null) return fromKey
        return when {
            name.contains("餐") || name.contains("饭") || name.contains("食") || name.contains("外卖") -> "🍚"
            name.contains("咖啡") || name.contains("奶茶") || name.contains("饮") -> "☕"
            name.contains("水果") -> "🍎"
            name.contains("菜") || name.contains("生鲜") -> "🥦"
            name.contains("零食") || name.contains("甜") -> "🧁"
            name.contains("购物") || name.contains("淘宝") || name.contains("网购") || name.contains("百货") -> "🛍"
            name.contains("交通") || name.contains("出行") || name.contains("打车") || name.contains("地铁") -> "🚌"
            name.contains("加油") || name.contains("充电") || name.contains("停车") || name.contains("车") -> "🚗"
            name.contains("房") || name.contains("租") || name.contains("物业") || name.contains("水电") -> "🏠"
            name.contains("话费") || name.contains("通讯") || name.contains("宽带") -> "📱"
            name.contains("医") || name.contains("药") || name.contains("健康") -> "💊"
            name.contains("运动") || name.contains("健身") -> "🏃"
            name.contains("娱乐") || name.contains("电影") || name.contains("游戏") -> "🎮"
            name.contains("红包") || name.contains("礼") || name.contains("人情") -> "🧧"
            name.contains("转账") -> "💸"
            name.contains("工资") || name.contains("薪") || name.contains("奖金") -> "💰"
            name.contains("退款") -> "↩️"
            else -> name.take(1).ifEmpty { "账" }
        }
    }

    fun forceOpaque(color: Int): Int = color or 0xFF000000.toInt()

    fun withAlpha(color: Int, alpha: Int): Int = Color.argb(
        alpha.coerceIn(0, 255),
        Color.red(color),
        Color.green(color),
        Color.blue(color),
    )

    fun dp(ctx: Context, value: Float): Int = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP,
        value,
        ctx.resources.displayMetrics,
    ).toInt()

    fun dp(ctx: Context, value: Int): Int = dp(ctx, value.toFloat())

    fun pillRect(
        ctx: Context,
        bg: Int,
        stroke: Int,
        radiusDp: Int,
        strokeDp: Float = 0f,
    ): GradientDrawable = GradientDrawable().apply {
        shape = GradientDrawable.RECTANGLE
        cornerRadius = dp(ctx, radiusDp).toFloat()
        setColor(bg)
        if (strokeDp > 0f && stroke != 0) {
            setStroke(dp(ctx, strokeDp).coerceAtLeast(1), stroke)
        }
    }

    fun topRoundedRect(ctx: Context, bg: Int, radiusDp: Int): GradientDrawable = GradientDrawable().apply {
        shape = GradientDrawable.RECTANGLE
        val r = dp(ctx, radiusDp).toFloat()
        cornerRadii = floatArrayOf(r, r, r, r, 0f, 0f, 0f, 0f)
        setColor(bg)
    }

    fun circleDrawable(ctx: Context, bg: Int, stroke: Int = 0, strokeDp: Float = 0f): GradientDrawable =
        GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(bg)
            if (strokeDp > 0f && stroke != 0) {
                setStroke(dp(ctx, strokeDp).coerceAtLeast(1), stroke)
            }
        }

    /** 基于 Canvas 自绘 7 类账户渠道矢量图标（对齐 Flutter `AccountChannelBadge`）。 */
    private class AccountBadgeView(
        ctx: Context,
        private val accountType: String,
        private val tone: Int,
        private val isDark: Boolean,
    ) : View(ctx) {
        init {
            background = pillRect(
                ctx,
                bg = withAlpha(tone, if (isDark) 42 else 28),
                stroke = withAlpha(tone, if (isDark) 78 else 56),
                radiusDp = 11,
                strokeDp = 0.8f,
            )
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val iconSize = width * 0.52f
            val left = (width - iconSize) / 2f
            val top = (height - iconSize) / 2f
            val s = iconSize / 24f
            canvas.save()
            canvas.translate(left, top)
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = tone
                style = Paint.Style.STROKE
                strokeWidth = 1.9f * s
                strokeCap = Paint.Cap.ROUND
                strokeJoin = Paint.Join.ROUND
            }
            val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = tone
                style = Paint.Style.FILL
            }
            when (accountType) {
                "alipay" -> {
                    canvas.drawRoundRect(RectF(3.5f * s, 3.5f * s, 20.5f * s, 20.5f * s), 4.2f * s, 4.2f * s, p)
                    canvas.drawLine(12f * s, 7f * s, 12f * s, 10.2f * s, p)
                    canvas.drawLine(7.8f * s, 10.2f * s, 16.2f * s, 10.2f * s, p)
                    canvas.drawPath(Path().apply {
                        moveTo(15.2f * s, 10.2f * s)
                        cubicTo(14.4f * s, 13.8f * s, 12.1f * s, 16.2f * s, 8.0f * s, 17.0f * s)
                    }, p)
                    canvas.drawPath(Path().apply {
                        moveTo(9.2f * s, 13.0f * s)
                        cubicTo(10.8f * s, 14.6f * s, 13.4f * s, 16.1f * s, 16.5f * s, 16.7f * s)
                    }, p)
                }
                "wechat" -> {
                    canvas.drawOval(RectF(3.0f * s, 4.2f * s, 14.8f * s, 13.8f * s), p)
                    canvas.drawOval(RectF(9.6f * s, 10.0f * s, 21.0f * s, 19.2f * s), p)
                    canvas.drawCircle(7.2f * s, 8.5f * s, 0.9f * s, fill)
                    canvas.drawCircle(10.6f * s, 8.5f * s, 0.9f * s, fill)
                }
                "exchange_cash" -> {
                    canvas.drawPath(Path().apply {
                        moveTo(12f * s, 3.5f * s); lineTo(20.5f * s, 12f * s)
                        lineTo(12f * s, 20.5f * s); lineTo(3.5f * s, 12f * s); close()
                    }, p)
                    canvas.drawPath(Path().apply {
                        moveTo(12f * s, 8.2f * s); lineTo(15.8f * s, 12f * s)
                        lineTo(12f * s, 15.8f * s); lineTo(8.2f * s, 12f * s); close()
                    }, p)
                }
                "bank" -> {
                    canvas.drawPath(Path().apply {
                        moveTo(3.5f * s, 9.5f * s); lineTo(12f * s, 4f * s); lineTo(20.5f * s, 9.5f * s); close()
                    }, p)
                    canvas.drawLine(6.5f * s, 9.5f * s, 6.5f * s, 17.5f * s, p)
                    canvas.drawLine(12f * s, 9.5f * s, 12f * s, 17.5f * s, p)
                    canvas.drawLine(17.5f * s, 9.5f * s, 17.5f * s, 17.5f * s, p)
                    canvas.drawLine(4f * s, 19.5f * s, 20f * s, 19.5f * s, p)
                }
                "credit_card" -> {
                    canvas.drawRoundRect(RectF(3f * s, 6f * s, 21f * s, 18f * s), 2.5f * s, 2.5f * s, p)
                    canvas.drawLine(3f * s, 10.5f * s, 21f * s, 10.5f * s, p)
                    canvas.drawLine(6.5f * s, 14.8f * s, 10.5f * s, 14.8f * s, p)
                }
                "cash" -> {
                    canvas.drawRoundRect(RectF(3f * s, 6.5f * s, 21f * s, 17.5f * s), 2.5f * s, 2.5f * s, p)
                    canvas.drawCircle(12f * s, 12f * s, 2.6f * s, p)
                }
                "brokerage_cash" -> {
                    canvas.drawLine(8f * s, 5f * s, 8f * s, 19f * s, p)
                    canvas.drawRect(RectF(6f * s, 9f * s, 10f * s, 15f * s), p)
                    canvas.drawLine(16f * s, 4f * s, 16f * s, 18f * s, p)
                    canvas.drawRect(RectF(14f * s, 7f * s, 18f * s, 13f * s), p)
                }
                else -> {
                    canvas.drawRoundRect(RectF(3.5f * s, 6f * s, 20.5f * s, 18.5f * s), 2.8f * s, 2.8f * s, p)
                    canvas.drawCircle(16.2f * s, 12.2f * s, 1.3f * s, fill)
                }
            }
            canvas.restore()
        }
    }
}
