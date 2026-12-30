package com.oneledger.oneledger_mobile.autobookkeeping

import android.content.Context
import android.graphics.Typeface
import android.os.Build
import android.text.TextUtils
import android.util.TypedValue
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.View
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.NumberPicker
import android.widget.ScrollView
import android.widget.TextView
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.SheetPalette
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.buildAccountChannelBadgeView
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.circleDrawable
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.dp
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.pillRect
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.topRoundedRect
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.withAlpha
import java.util.Calendar
import kotlin.math.min

/**
 * 原生底部确认面板的子弹窗集合：
 * 1. [buildAccountPickerOverlay]：对齐 Flutter `showQuickEntryAccountPicker` 的账户列表抽屉；
 * 2. [buildDateTimePickerOverlay]：支持快捷跳转 + 月历选日 + 时分滚轮的时间选择器。
 */
object OverlaySubPickers {

    /** 构建限制最大高度的垂直滚动容器（避免少项过度留白、多项撑爆屏幕；支持按输入法高度动态微调）。 */
    class MaxHeightScrollView(ctx: Context, private var maxHeightPx: Int) : ScrollView(ctx) {
        /** 仅在最大高度变化时更新并触发重排，避免常规场景多余布局开销。 */
        fun updateMaxHeight(newMaxPx: Int) {
            if (newMaxPx == maxHeightPx) return
            maxHeightPx = newMaxPx
            requestLayout()
        }

        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            val capped = MeasureSpec.makeMeasureSpec(maxHeightPx, MeasureSpec.AT_MOST)
            super.onMeasure(widthMeasureSpec, capped)
        }
    }

    /** 构建与「记一笔」视觉一致的底部账户选择弹窗。 */
    fun buildAccountPickerOverlay(
        ctx: Context,
        p: SheetPalette,
        accounts: List<AccountSnapshot>,
        selectedId: String?,
        bottomInsetPx: Int,
        onSelect: (AccountSnapshot) -> Unit,
        onDismiss: () -> Unit,
    ): View {
        val root = FrameLayout(ctx).apply {
            setBackgroundColor(p.scrim)
            // 显式抬高整层子浮层 Z 轴，防止主面板 elevation 把遮罩与账户卡片画在后面。
            elevation = dp(ctx, 32).toFloat()
            translationZ = dp(ctx, 32).toFloat()
            isClickable = true
            setOnClickListener { onDismiss() }
        }
        val cardRadius = p.cornerRadiusDp + 6
        val card = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            background = topRoundedRect(ctx, p.surface, cardRadius)
            setPadding(dp(ctx, 16), dp(ctx, 12), dp(ctx, 16), dp(ctx, 14) + bottomInsetPx)
            elevation = dp(ctx, 8).toFloat()
            isClickable = true
            isFocusable = true
        }
        val params = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM,
        ).apply {
            marginStart = dp(ctx, 8)
            marginEnd = dp(ctx, 8)
        }
        root.addView(card, params)

        // 顶部手柄 + 标题行
        card.addView(View(ctx).apply {
            background = pillRect(ctx, withAlpha(p.textDim, 90), 0, 99)
            layoutParams = LinearLayout.LayoutParams(dp(ctx, 36), dp(ctx, 4)).apply {
                gravity = Gravity.CENTER_HORIZONTAL
                bottomMargin = dp(ctx, 10)
            }
        })
        val header = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dp(ctx, 10))
        }
        header.addView(TextView(ctx).apply {
            text = "选择账户"
            setTextColor(p.text)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15.5f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        })
        header.addView(TextView(ctx).apply {
            text = "✕"
            gravity = Gravity.CENTER
            setTextColor(p.textDim)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            layoutParams = LinearLayout.LayoutParams(dp(ctx, 30), dp(ctx, 30))
            setOnClickListener { onDismiss() }
        })
        card.addView(header)

        val maxListHeight = (ctx.resources.displayMetrics.heightPixels * 0.56f).toInt().coerceAtLeast(dp(ctx, 220))
        val scroll = MaxHeightScrollView(ctx, maxListHeight).apply { isVerticalScrollBarEnabled = false }
        val listCol = LinearLayout(ctx).apply { orientation = LinearLayout.VERTICAL }

        if (accounts.isEmpty()) {
            listCol.addView(TextView(ctx).apply {
                text = "暂无可用账户，请先打开 OneLedger 同步账户"
                gravity = Gravity.CENTER
                setTextColor(p.textDim)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                setPadding(0, dp(ctx, 22), 0, dp(ctx, 22))
            })
        } else {
            accounts.forEachIndexed { index, acc ->
                val isSel = acc.id == selectedId
                val row = LinearLayout(ctx).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.CENTER_VERTICAL
                    setPadding(dp(ctx, 10), dp(ctx, 9), dp(ctx, 10), dp(ctx, 9))
                    background = pillRect(
                        ctx,
                        bg = if (isSel) p.primaryContainer else p.surfaceRaised,
                        stroke = if (isSel) p.primary else p.rimBorder,
                        radiusDp = 12,
                        strokeDp = if (isSel) 1.1f else 0.8f,
                    )
                    layoutParams = LinearLayout.LayoutParams(
                        LinearLayout.LayoutParams.MATCH_PARENT,
                        LinearLayout.LayoutParams.WRAP_CONTENT,
                    ).apply {
                        if (index > 0) topMargin = dp(ctx, 6)
                    }
                    setOnClickListener { onSelect(acc) }
                }

                row.addView(buildAccountChannelBadgeView(ctx, acc.accountType, p, sizeDp = 34))

                val infoCol = LinearLayout(ctx).apply {
                    orientation = LinearLayout.VERTICAL
                    layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                        marginStart = dp(ctx, 10)
                        marginEnd = dp(ctx, 8)
                    }
                }
                infoCol.addView(TextView(ctx).apply {
                    text = acc.name
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.END
                    setTextColor(p.text)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
                    typeface = Typeface.DEFAULT_BOLD
                })
                infoCol.addView(TextView(ctx).apply {
                    text = OverlaySheetTheme.accountTypeLabel(acc.accountType)
                    setTextColor(p.textDim)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                })
                row.addView(infoCol)

                row.addView(TextView(ctx).apply {
                    text = AutoTextSanitizer.formatCurrencyWithSymbol(acc.currentBalance, acc.currency, p.privacyMode)
                    setTextColor(p.text)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                    typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
                })
                if (isSel) {
                    row.addView(TextView(ctx).apply {
                        text = "✓"
                        setTextColor(p.primaryOnSurface)
                        setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
                        typeface = Typeface.DEFAULT_BOLD
                        setPadding(dp(ctx, 7), 0, 0, 0)
                    })
                }
                listCol.addView(row)
            }
        }
        scroll.addView(listCol)
        card.addView(scroll)
        animateSlideIn(ctx, card)
        return root
    }

    /** 构建支持快捷日期 + 紧凑月历 + 时分滚轮的底部时间选择弹窗。 */
    fun buildDateTimePickerOverlay(
        ctx: Context,
        p: SheetPalette,
        initialMs: Long,
        originalBillMs: Long,
        bottomInsetPx: Int,
        onConfirm: (Long) -> Unit,
        onDismiss: () -> Unit,
    ): View {
        val selectedCal = Calendar.getInstance().apply { timeInMillis = initialMs }
        var viewYear = selectedCal.get(Calendar.YEAR)
        var viewMonth = selectedCal.get(Calendar.MONTH)
        var selYear = viewYear
        var selMonth = viewMonth
        var selDay = selectedCal.get(Calendar.DAY_OF_MONTH)
        var selHour = selectedCal.get(Calendar.HOUR_OF_DAY)
        var selMinute = selectedCal.get(Calendar.MINUTE)
        val todayCal = Calendar.getInstance()

        val root = FrameLayout(ctx).apply {
            setBackgroundColor(p.scrim)
            // 显式抬高整层子浮层 Z 轴，防止主面板 elevation 把遮罩与时间选择器画在后面。
            elevation = dp(ctx, 32).toFloat()
            translationZ = dp(ctx, 32).toFloat()
            isClickable = true
            setOnClickListener { onDismiss() }
        }
        val card = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            background = topRoundedRect(ctx, p.surface, p.cornerRadiusDp + 6)
            setPadding(dp(ctx, 16), dp(ctx, 12), dp(ctx, 16), dp(ctx, 14) + bottomInsetPx)
            elevation = dp(ctx, 8).toFloat()
            isClickable = true
            isFocusable = true
        }
        val params = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM,
        ).apply {
            marginStart = dp(ctx, 8)
            marginEnd = dp(ctx, 8)
        }
        root.addView(card, params)

        // 顶栏：取消 | 选择时间 | 确定
        val header = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dp(ctx, 10))
        }
        header.addView(TextView(ctx).apply {
            text = "取消"
            setTextColor(p.textDim)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
            setPadding(dp(ctx, 6), dp(ctx, 4), dp(ctx, 10), dp(ctx, 4))
            setOnClickListener { onDismiss() }
        })
        header.addView(TextView(ctx).apply {
            text = "选择日期与时间"
            gravity = Gravity.CENTER
            setTextColor(p.text)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        })
        header.addView(TextView(ctx).apply {
            text = "确定"
            setTextColor(p.primaryOnSurface)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(ctx, 10), dp(ctx, 4), dp(ctx, 6), dp(ctx, 4))
            setOnClickListener {
                val result = Calendar.getInstance().apply {
                    set(Calendar.YEAR, selYear)
                    set(Calendar.MONTH, selMonth)
                    set(Calendar.DAY_OF_MONTH, selDay)
                    set(Calendar.HOUR_OF_DAY, selHour)
                    set(Calendar.MINUTE, selMinute)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis
                onConfirm(result)
            }
        })
        card.addView(header)

        // 快捷定位胶囊：现在 / 今天 / 昨天 / 原账单
        val quickRow = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dp(ctx, 10))
        }
        val monthTitle = TextView(ctx).apply {
            gravity = Gravity.CENTER
            setTextColor(p.text)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        val gridContainer = LinearLayout(ctx).apply { orientation = LinearLayout.VERTICAL }

        val themedPickerCtx = ContextThemeWrapper(
            ctx,
            if (p.isDark) android.R.style.Theme_DeviceDefault else android.R.style.Theme_DeviceDefault_Light,
        )
        val hourPicker = buildCompactPicker(themedPickerCtx, p, 0, 23, selHour) { selHour = it }
        val minutePicker = buildCompactPicker(themedPickerCtx, p, 0, 59, selMinute) { selMinute = it }

        lateinit var renderCalendar: () -> Unit
        fun applyTarget(ms: Long, updateTime: Boolean) {
            val c = Calendar.getInstance().apply { timeInMillis = ms }
            selYear = c.get(Calendar.YEAR)
            selMonth = c.get(Calendar.MONTH)
            selDay = c.get(Calendar.DAY_OF_MONTH)
            viewYear = selYear
            viewMonth = selMonth
            if (updateTime) {
                selHour = c.get(Calendar.HOUR_OF_DAY)
                selMinute = c.get(Calendar.MINUTE)
                hourPicker.value = selHour
                minutePicker.value = selMinute
            }
            renderCalendar()
        }

        val quickItems = listOf(
            "现在" to { applyTarget(System.currentTimeMillis(), updateTime = true) },
            "今天" to { applyTarget(System.currentTimeMillis(), updateTime = false) },
            "昨天" to { applyTarget(System.currentTimeMillis() - 86_400_000L, updateTime = false) },
            "原账单" to { applyTarget(originalBillMs, updateTime = true) },
        )
        quickItems.forEachIndexed { idx, (label, action) ->
            quickRow.addView(TextView(ctx).apply {
                text = label
                gravity = Gravity.CENTER
                setTextColor(p.text)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                setPadding(dp(ctx, 11), dp(ctx, 5), dp(ctx, 11), dp(ctx, 5))
                background = pillRect(ctx, p.surfaceRaised, p.rimBorder, 99, strokeDp = 0.8f)
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { if (idx > 0) marginStart = dp(ctx, 6) }
                setOnClickListener { action() }
            })
        }
        card.addView(quickRow)

        // 月份切换条
        val monthBar = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dp(ctx, 6))
        }
        monthBar.addView(buildMonthNavBtn(ctx, p, "‹") {
            if (viewMonth == 0) { viewYear -= 1; viewMonth = 11 } else viewMonth -= 1
            renderCalendar()
        })
        monthBar.addView(monthTitle)
        monthBar.addView(buildMonthNavBtn(ctx, p, "›") {
            if (viewMonth == 11) { viewYear += 1; viewMonth = 0 } else viewMonth += 1
            renderCalendar()
        })
        card.addView(monthBar)

        // 星期头（周一至周日）
        val weekRow = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, 0, 0, dp(ctx, 4))
        }
        for (w in listOf("一", "二", "三", "四", "五", "六", "日")) {
            weekRow.addView(TextView(ctx).apply {
                text = w
                gravity = Gravity.CENTER
                setTextColor(p.textDim)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            })
        }
        card.addView(weekRow)
        card.addView(gridContainer)

        renderCalendar = {
            monthTitle.text = "${viewYear}年${viewMonth + 1}月"
            gridContainer.removeAllViews()
            val firstDay = Calendar.getInstance().apply {
                set(Calendar.YEAR, viewYear)
                set(Calendar.MONTH, viewMonth)
                set(Calendar.DAY_OF_MONTH, 1)
            }
            val startOffset = (firstDay.get(Calendar.DAY_OF_WEEK) + 5) % 7
            val cursor = (firstDay.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, -startOffset) }
            val cellH = dp(ctx, 34)
            for (r in 0 until 6) {
                val row = LinearLayout(ctx).apply {
                    orientation = LinearLayout.HORIZONTAL
                    setPadding(0, dp(ctx, 1), 0, dp(ctx, 1))
                }
                for (c in 0 until 7) {
                    val y = cursor.get(Calendar.YEAR)
                    val m = cursor.get(Calendar.MONTH)
                    val d = cursor.get(Calendar.DAY_OF_MONTH)
                    val inMonth = m == viewMonth && y == viewYear
                    val isSelected = y == selYear && m == selMonth && d == selDay
                    val isToday = y == todayCal.get(Calendar.YEAR) &&
                        m == todayCal.get(Calendar.MONTH) &&
                        d == todayCal.get(Calendar.DAY_OF_MONTH)

                    val cellWrap = FrameLayout(ctx).apply {
                        layoutParams = LinearLayout.LayoutParams(0, cellH, 1f)
                        setOnClickListener {
                            selYear = y; selMonth = m; selDay = d
                            viewYear = y; viewMonth = m
                            renderCalendar()
                        }
                    }
                    val badge = TextView(ctx).apply {
                        text = d.toString()
                        gravity = Gravity.CENTER
                        setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                        setTextColor(
                            when {
                                isSelected -> p.onPrimary
                                inMonth -> p.text
                                else -> withAlpha(p.textDim, 110)
                            },
                        )
                        typeface = if (isSelected || isToday) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
                        val sz = dp(ctx, 30)
                        layoutParams = FrameLayout.LayoutParams(sz, sz, Gravity.CENTER)
                        background = when {
                            isSelected -> circleDrawable(ctx, p.primary)
                            isToday -> circleDrawable(ctx, 0, p.primary, strokeDp = 1f)
                            else -> null
                        }
                    }
                    cellWrap.addView(badge)
                    row.addView(cellWrap)
                    cursor.add(Calendar.DAY_OF_MONTH, 1)
                }
                gridContainer.addView(row)
                // 若第 5 行之后已完全进入下月则提前收尾，使布局更紧凑。
                if (r == 4 && cursor.get(Calendar.MONTH) != viewMonth) break
            }
        }
        renderCalendar()

        // 时间滚轮区（小时 : 分钟）
        val divider = View(ctx).apply {
            setBackgroundColor(p.rimBorder)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(ctx, 1).coerceAtLeast(1),
            ).apply {
                topMargin = dp(ctx, 8)
                bottomMargin = dp(ctx, 6)
            }
        }
        card.addView(divider)

        val timeRow = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = pillRect(ctx, p.surfaceRaised, p.rimBorder, 14, strokeDp = 0.8f)
            setPadding(dp(ctx, 14), dp(ctx, 2), dp(ctx, 14), dp(ctx, 2))
        }
        timeRow.addView(TextView(ctx).apply {
            text = "时间"
            setTextColor(p.textDim)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        })
        timeRow.addView(hourPicker)
        timeRow.addView(TextView(ctx).apply {
            text = ":"
            setTextColor(p.text)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(ctx, 8), 0, dp(ctx, 8), 0)
        })
        timeRow.addView(minutePicker)
        card.addView(timeRow)

        animateSlideIn(ctx, card)
        return root
    }

    private fun buildCompactPicker(
        ctx: Context,
        p: SheetPalette,
        minVal: Int,
        maxVal: Int,
        initial: Int,
        onChange: (Int) -> Unit,
    ): NumberPicker = NumberPicker(ctx).apply {
        minValue = minVal
        maxValue = maxVal
        value = initial.coerceIn(minVal, maxVal)
        wrapSelectorWheel = true
        descendantFocusability = NumberPicker.FOCUS_BLOCK_DESCENDANTS
        setFormatter { v -> String.format(java.util.Locale.CHINA, "%02d", v) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            textColor = p.text
            selectionDividerHeight = dp(ctx, 1).coerceAtLeast(1)
        }
        setOnValueChangedListener { _, _, newVal -> onChange(newVal) }
        layoutParams = LinearLayout.LayoutParams(dp(ctx, 64), dp(ctx, 108))
    }

    private fun buildMonthNavBtn(ctx: Context, p: SheetPalette, glyph: String, onClick: () -> Unit): TextView =
        TextView(ctx).apply {
            text = glyph
            gravity = Gravity.CENTER
            setTextColor(p.text)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            background = pillRect(ctx, p.surfaceRaised, p.rimBorder, 99, strokeDp = 0.8f)
            val sz = dp(ctx, 30)
            layoutParams = LinearLayout.LayoutParams(sz, sz)
            setOnClickListener { onClick() }
        }

    private fun animateSlideIn(ctx: Context, card: View) {
        val offset = min(dp(ctx, 260), ctx.resources.displayMetrics.heightPixels / 3).toFloat()
        card.translationY = offset
        card.animate().translationY(0f).setDuration(200L).setInterpolator(DecelerateInterpolator()).start()
    }
}
