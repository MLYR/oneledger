package com.oneledger.oneledger_mobile.autobookkeeping

import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.os.Build
import android.text.InputType
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsAnimation
import android.view.animation.DecelerateInterpolator
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import com.oneledger.oneledger_mobile.R
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.SheetPalette
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.circleDrawable
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.dp
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.pillRect
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.topRoundedRect
import com.oneledger.oneledger_mobile.autobookkeeping.OverlaySheetTheme.withAlpha
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * 底部弹出确认面板构建器（对齐 OneLedger「记一笔」交互与软件内亮暗配色）。
 *
 * 1. 两级分类 4 列网格（点击有子类的一级分类滑入二级细分视图，首格固定「不细分」）；
 * 2. 边框化「备注 | 金额」一体框直接可编辑（单击即拉起输入法，无需二级编辑托盘）；
 * 3. 时间胶囊弹出月历 + 时分滚轮；账户胶囊弹出与「记一笔」一致的账户列表；
 * 4. 完整遵循软件内 `OverlayThemeSnapshot` 亮暗模式与主题配色。
 */
object BottomConfirmSheetBuilder {

    /** 面板交互回调集合，由宿主 [QuickConfirmOverlayManager] 绑定管线。 */
    interface Callbacks {
        fun onSave(draft: MatchedAutoDraft)
        fun onCancel(draft: MatchedAutoDraft)
        fun onUserInteracted()
    }

    /** 拦截返回键（优先关闭子浮层，其次退回一级分类，最后关闭面板）的根容器。 */
    private class OverlayRootLayout(ctx: Context) : FrameLayout(ctx) {
        var onBackPressed: (() -> Boolean)? = null
        override fun dispatchKeyEvent(event: KeyEvent?): Boolean {
            if (event?.keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
                if (onBackPressed?.invoke() == true) return true
            }
            return super.dispatchKeyEvent(event)
        }
    }

    /** 计算系统输入法弹出时面板需要通过 GPU translationY 上抬的像素高度（过滤导航栏重叠，禁止负值）。 */
    internal fun computeImeLiftPx(imeBottomPx: Int, navBottomPx: Int): Int =
        maxOf(0, imeBottomPx - navBottomPx)

    /**
     * 计算系统输入法弹出时分类滚动区的最大高度：
     * 常规屏幕保持完整默认高度零重排，整卡直接随输入法平滑上移；
     * 仅当极矮屏确实会撞近顶部状态栏时，温和压缩滚动区高度（至少保留 1 行分类可滚），绝不隐藏分类。
     */
    internal fun computeCategoryMaxHeightPx(
        defaultMaxPx: Int,
        fullSheetHeightPx: Int,
        currentCategoryHeightPx: Int,
        targetImeBottomPx: Int,
        navBottomPx: Int,
        rootHeightPx: Int,
        topInsetPx: Int,
        minGapPx: Int,
        minCategoryPx: Int,
    ): Int {
        if (targetImeBottomPx <= 0 || rootHeightPx <= 0 || fullSheetHeightPx <= 0) {
            return defaultMaxPx
        }
        val lift = computeImeLiftPx(targetImeBottomPx, navBottomPx)
        val nonCategoryHeight = maxOf(0, fullSheetHeightPx - currentCategoryHeightPx)
        val availableForCategory =
            (rootHeightPx - topInsetPx - minGapPx - lift) - nonCategoryHeight
        if (availableForCategory >= defaultMaxPx) return defaultMaxPx
        return availableForCategory.coerceIn(minCategoryPx.coerceAtMost(defaultMaxPx), defaultMaxPx)
    }

    /** 构建全屏半透明遮罩 + 底部圆角确认面板。 */
    fun build(
        uiCtx: Context,
        initialDraft: MatchedAutoDraft,
        accounts: List<AccountSnapshot>,
        categories: List<CategorySnapshot>,
        overlayTheme: OverlayThemeSnapshot?,
        bottomInsetPx: Int,
        callbacks: Callbacks,
    ): View {
        val p = OverlaySheetTheme.resolveOverlayPalette(uiCtx, overlayTheme)
        var txType = initialDraft.txType
        var accountId = initialDraft.accountId
        var accountName = initialDraft.accountName
        var categoryId = initialDraft.categoryId
        var categoryName = initialDraft.categoryName
        var occurredAtMs = initialDraft.occurredAtMs
        var drilledParentId: String? = null
        var activeSubOverlay: View? = null
        var currentBottomInset = bottomInsetPx
        var statusTopInset = 0
        var lastImeBottom = 0
        var fullSheetHeightPx = 0
        var fullCategoryHeightPx = 0
        var activeCategoryScroll: OverlaySubPickers.MaxHeightScrollView? = null
        val rootCatDefaultMaxPx = dp(uiCtx, 188)
        val childCatDefaultMaxPx = dp(uiCtx, 156)
        val minCategoryHeightPx = dp(uiCtx, 86)
        var activeCategoryDefaultMaxPx = rootCatDefaultMaxPx
        var activeCategoryMaxPx = rootCatDefaultMaxPx
        var imeAnimating = false
        val bleedHeightPx = dp(uiCtx, 48)
        val imeThresholdPx = dp(uiCtx, 80)
        val minTopGapPx = dp(uiCtx, 12)

        val root = OverlayRootLayout(uiCtx).apply {
            setBackgroundColor(p.scrim)
            isFocusableInTouchMode = true
        }

        // 面板上抬时无缝垫底的纯色防露缝延伸条（放在 sheet 之前避免遮挡圆角主体）。
        val bottomBleed = View(uiCtx).apply {
            setBackgroundColor(p.surface)
            visibility = View.INVISIBLE
            elevation = dp(uiCtx, 8).toFloat()
        }
        root.addView(
            bottomBleed,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                bleedHeightPx,
                Gravity.BOTTOM,
            ),
        )

        val sheet = LinearLayout(uiCtx).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(uiCtx, 16), dp(uiCtx, 12), dp(uiCtx, 16), dp(uiCtx, 16) + bottomInsetPx)
            background = topRoundedRect(uiCtx, p.surface, p.cornerRadiusDp + 6)
            elevation = dp(uiCtx, 8).toFloat()
            isClickable = true
            isFocusable = true
            isFocusableInTouchMode = true
        }
        root.addView(
            sheet,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM,
            ),
        )

        val noteEdit = EditText(uiCtx)
        val amountEdit = EditText(uiCtx)

        fun activeCurrency(): String =
            accounts.firstOrNull { it.id == accountId }?.currency ?: "CNY"

        fun hideKeyboard() {
            val imm = uiCtx.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            imm?.hideSoftInputFromWindow(root.windowToken, 0)
            sheet.requestFocus()
        }

        fun resolveCategoryDisplay(): String? {
            val cat = OverlaySheetTheme.findCategoryById(categories, categoryId)
            return cat?.displayName ?: categoryName
        }

        fun readDraft(normalizedAmount: String? = null): MatchedAutoDraft {
            val rawAmt = normalizedAmount
                ?: AutoTextSanitizer.normalizeAmountCandidate(amountEdit.text.toString())
                ?: initialDraft.amount
            val cleanNote = noteEdit.text.toString().trim()
            return initialDraft.copy(
                txType = txType,
                accountId = accountId,
                accountName = accountName,
                categoryId = categoryId,
                categoryName = resolveCategoryDisplay(),
                amount = rawAmt,
                note = cleanNote.ifEmpty { initialDraft.note },
                occurredAtMs = occurredAtMs,
            )
        }

        fun closeSubOverlay() {
            val sub = activeSubOverlay ?: return
            root.removeView(sub)
            activeSubOverlay = null
        }

        // 点击遮罩关闭面板（若有子浮层则仅关闭子浮层）。
        root.setOnClickListener {
            hideKeyboard()
            if (activeSubOverlay != null) {
                closeSubOverlay()
            } else {
                callbacks.onCancel(readDraft())
            }
        }

        // 1. 顶部拖拽手柄 + 品牌行 + 支出/收入切换
        sheet.addView(View(uiCtx).apply {
            background = pillRect(uiCtx, withAlpha(p.textDim, 90), 0, 99)
            layoutParams = LinearLayout.LayoutParams(dp(uiCtx, 36), dp(uiCtx, 4)).apply {
                gravity = Gravity.CENTER_HORIZONTAL
                bottomMargin = dp(uiCtx, 10)
            }
        })

        val header = LinearLayout(uiCtx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dp(uiCtx, 10))
        }
        val logo = ImageView(uiCtx).apply {
            setImageResource(R.drawable.ic_splash_logo)
            scaleType = ImageView.ScaleType.FIT_CENTER
            layoutParams = LinearLayout.LayoutParams(dp(uiCtx, 24), dp(uiCtx, 24)).apply {
                marginEnd = dp(uiCtx, 7)
            }
        }
        val brandRow = LinearLayout(uiCtx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        brandRow.addView(TextView(uiCtx).apply {
            text = "洞见账"
            setTextColor(p.text)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.DEFAULT_BOLD
        })
        brandRow.addView(TextView(uiCtx).apply {
            text = "${initialDraft.sourceAppLabel} · ${channelDisplayLabel(initialDraft.channel)}"
            setTextColor(p.primaryOnSurface)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
            setPadding(dp(uiCtx, 7), dp(uiCtx, 2), dp(uiCtx, 7), dp(uiCtx, 2))
            background = pillRect(uiCtx, p.primaryContainer, 0, 99)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { marginStart = dp(uiCtx, 6) }
        })
        if (initialDraft.isPossibleDuplicate) {
            brandRow.addView(TextView(uiCtx).apply {
                text = "疑似重复"
                setTextColor(p.warnText)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 10f)
                typeface = Typeface.DEFAULT_BOLD
                setPadding(dp(uiCtx, 6), dp(uiCtx, 2), dp(uiCtx, 6), dp(uiCtx, 2))
                background = pillRect(uiCtx, p.warnBg, 0, 99)
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { marginStart = dp(uiCtx, 4) }
            })
        }
        val expenseTab = TextView(uiCtx).apply {
            text = "支出"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            setPadding(dp(uiCtx, 9), dp(uiCtx, 4), dp(uiCtx, 9), dp(uiCtx, 4))
        }
        val slashView = TextView(uiCtx).apply {
            text = "/"
            setTextColor(p.textDim)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
        }
        val incomeTab = TextView(uiCtx).apply {
            text = "收入"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            setPadding(dp(uiCtx, 9), dp(uiCtx, 4), dp(uiCtx, 9), dp(uiCtx, 4))
        }
        header.addView(logo)
        header.addView(brandRow)
        header.addView(expenseTab)
        header.addView(slashView)
        header.addView(incomeTab)
        sheet.addView(header)

        // 2. 两级分类 4 列网格区（编辑软键盘弹出时自动折叠，保证输入框与保存按钮始终完整可见）
        val categorySection = LinearLayout(uiCtx).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            )
        }
        sheet.addView(categorySection)

        // 3. 紧凑摘要行 + 金额校验错误行
        val summaryLine = TextView(uiCtx).apply {
            setTextColor(p.textDim)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            setPadding(dp(uiCtx, 2), dp(uiCtx, 8), dp(uiCtx, 2), dp(uiCtx, 4))
        }
        val errorText = TextView(uiCtx).apply {
            setTextColor(p.danger)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            visibility = View.GONE
            setPadding(dp(uiCtx, 2), 0, dp(uiCtx, 2), dp(uiCtx, 4))
        }
        sheet.addView(summaryLine)
        sheet.addView(errorText)

        // 4. 原地可编辑「备注 | 金额」一体框（单击即直接弹出系统输入法）
        val boxContainer = LinearLayout(uiCtx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(uiCtx, 12), dp(uiCtx, 6), dp(uiCtx, 12), dp(uiCtx, 6))
            background = pillRect(uiCtx, p.surfaceRaised, p.rimBorder, 14, strokeDp = 1f)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { bottomMargin = dp(uiCtx, 10) }
        }
        val notePrefix = TextView(uiCtx).apply {
            text = "备注"
            setTextColor(p.textDim)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            setPadding(0, 0, dp(uiCtx, 6), 0)
        }
        noteEdit.apply {
            setText(initialDraft.note.ifBlank { initialDraft.merchant ?: "" })
            hint = "添加备注…"
            setTextColor(p.text)
            setHintTextColor(withAlpha(p.textDim, 170))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
            background = null
            isSingleLine = true
            maxLines = 1
            imeOptions = EditorInfo.IME_ACTION_DONE
            setPadding(0, dp(uiCtx, 7), dp(uiCtx, 6), dp(uiCtx, 7))
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        val fieldDivider = View(uiCtx).apply {
            setBackgroundColor(p.rimBorder)
            layoutParams = LinearLayout.LayoutParams(dp(uiCtx, 1).coerceAtLeast(1), dp(uiCtx, 20)).apply {
                marginStart = dp(uiCtx, 4)
                marginEnd = dp(uiCtx, 8)
            }
        }
        val currencySymbolView = TextView(uiCtx).apply {
            text = AutoTextSanitizer.currencySymbol(activeCurrency())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
            setPadding(0, 0, dp(uiCtx, 2), 0)
        }
        amountEdit.apply {
            setText(initialDraft.amount)
            hint = "0.00"
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL
            gravity = Gravity.END or Gravity.CENTER_VERTICAL
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18.5f)
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
            setHintTextColor(withAlpha(p.textDim, 160))
            background = null
            isSingleLine = true
            maxLines = 1
            imeOptions = EditorInfo.IME_ACTION_DONE
            setPadding(0, dp(uiCtx, 6), 0, dp(uiCtx, 6))
            minWidth = dp(uiCtx, 82)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            )
        }
        boxContainer.addView(notePrefix)
        boxContainer.addView(noteEdit)
        boxContainer.addView(fieldDivider)
        boxContainer.addView(currencySymbolView)
        boxContainer.addView(amountEdit)
        sheet.addView(boxContainer)

        val focusListener = View.OnFocusChangeListener { _, _ ->
            val anyFocused = noteEdit.hasFocus() || amountEdit.hasFocus()
            if (anyFocused) {
                callbacks.onUserInteracted()
                errorText.visibility = View.GONE
            }
            boxContainer.background = pillRect(
                uiCtx,
                bg = p.surfaceRaised,
                stroke = if (anyFocused) p.primary else p.rimBorder,
                radiusDp = 14,
                strokeDp = if (anyFocused) 1.3f else 1f,
            )
        }
        noteEdit.onFocusChangeListener = focusListener
        amountEdit.onFocusChangeListener = focusListener
        val doneListener = TextView.OnEditorActionListener { _, actionId, _ ->
            if (actionId == EditorInfo.IME_ACTION_DONE) {
                hideKeyboard()
                true
            } else {
                false
            }
        }
        noteEdit.setOnEditorActionListener(doneListener)
        amountEdit.setOnEditorActionListener(doneListener)

        // 5. 动作胶囊：日期时间 | 资产账户
        val pillRow = LinearLayout(uiCtx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { bottomMargin = dp(uiCtx, 13) }
        }
        val datePill = makeActionPill(uiCtx, p)
        val accountPill = makeActionPill(uiCtx, p).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { marginStart = dp(uiCtx, 8) }
        }
        pillRow.addView(datePill)
        pillRow.addView(accountPill)
        sheet.addView(pillRow)

        // 6. 底部按钮：取消 | 保存
        val footer = LinearLayout(uiCtx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val cancelBtn = TextView(uiCtx).apply {
            text = "取消"
            gravity = Gravity.CENTER
            setTextColor(p.text)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(uiCtx, 12), 0, dp(uiCtx, 12))
            background = pillRect(uiCtx, p.cancelBg, p.rimBorder, 99, strokeDp = 0.8f)
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                marginEnd = dp(uiCtx, 10)
            }
            setOnClickListener {
                hideKeyboard()
                callbacks.onCancel(readDraft())
            }
        }
        val saveBtn = TextView(uiCtx).apply {
            text = "保存"
            gravity = Gravity.CENTER
            setTextColor(p.onPrimary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(uiCtx, 12), 0, dp(uiCtx, 12))
            background = pillRect(uiCtx, p.primary, 0, 99)
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.85f)
            setOnClickListener {
                val normalized = AutoTextSanitizer.normalizeAmountCandidate(amountEdit.text.toString())
                if (normalized == null) {
                    errorText.text = "请输入大于 0 的有效金额"
                    errorText.visibility = View.VISIBLE
                    amountEdit.requestFocus()
                    val imm = uiCtx.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
                    imm?.showSoftInput(amountEdit, InputMethodManager.SHOW_IMPLICIT)
                    return@setOnClickListener
                }
                hideKeyboard()
                callbacks.onSave(readDraft(normalized))
            }
        }
        footer.addView(cancelBtn)
        footer.addView(saveBtn)
        sheet.addView(footer)

        lateinit var renderCategories: () -> Unit
        lateinit var refreshSummary: () -> Unit

        refreshSummary = {
            val isIncome = txType == "income"
            expenseTab.setTextColor(if (!isIncome) p.primaryOnSurface else p.textDim)
            expenseTab.typeface = if (!isIncome) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
            expenseTab.background = if (!isIncome) {
                pillRect(uiCtx, p.primaryContainer, p.primary, 99, strokeDp = 1f)
            } else null
            incomeTab.setTextColor(if (isIncome) p.income else p.textDim)
            incomeTab.typeface = if (isIncome) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
            incomeTab.background = if (isIncome) {
                pillRect(uiCtx, p.incomeSoft, p.income, 99, strokeDp = 1f)
            } else null

            val amountTint = if (isIncome) p.income else p.primaryOnSurface
            currencySymbolView.text = AutoTextSanitizer.currencySymbol(activeCurrency())
            currencySymbolView.setTextColor(amountTint)
            amountEdit.setTextColor(amountTint)
            summaryLine.text = "${accountName ?: "选择账户"} · ${resolveCategoryDisplay() ?: "未分类"}"
            datePill.text = "${formatDateTimeBadge(occurredAtMs)} ▾"
            accountPill.text = "${accountName ?: "选择账户"} ▾"
        }

        renderCategories = {
            categorySection.removeAllViews()
            activeCategoryScroll = null
            val roots = OverlaySheetTheme.resolveRootCategories(categories, txType)
            if (roots.isEmpty()) {
                categorySection.addView(TextView(uiCtx).apply {
                    text = "暂无该方向分类，可直接保存"
                    gravity = Gravity.CENTER
                    setTextColor(p.textDim)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                    setPadding(0, dp(uiCtx, 18), 0, dp(uiCtx, 18))
                })
            } else {
                val drilledParent = drilledParentId?.let { pid -> roots.firstOrNull { it.id == pid } }
                if (drilledParent == null) {
                    drilledParentId = null
                    activeCategoryDefaultMaxPx = rootCatDefaultMaxPx
                    activeCategoryMaxPx = if (lastImeBottom > imeThresholdPx) {
                        computeCategoryMaxHeightPx(
                            defaultMaxPx = rootCatDefaultMaxPx,
                            fullSheetHeightPx = fullSheetHeightPx,
                            currentCategoryHeightPx = fullCategoryHeightPx,
                            targetImeBottomPx = lastImeBottom,
                            navBottomPx = currentBottomInset,
                            rootHeightPx = root.height,
                            topInsetPx = statusTopInset,
                            minGapPx = minTopGapPx,
                            minCategoryPx = minCategoryHeightPx,
                        )
                    } else {
                        rootCatDefaultMaxPx
                    }
                    val scroll = OverlaySubPickers.MaxHeightScrollView(uiCtx, activeCategoryMaxPx).apply {
                        isVerticalScrollBarEnabled = false
                    }
                    activeCategoryScroll = scroll
                    val grid = LinearLayout(uiCtx).apply { orientation = LinearLayout.VERTICAL }
                    val rows = (roots.size + 3) / 4
                    for (r in 0 until rows) {
                        val rowView = LinearLayout(uiCtx).apply {
                            orientation = LinearLayout.HORIZONTAL
                            setPadding(0, dp(uiCtx, 4), 0, dp(uiCtx, 6))
                        }
                        for (c in 0 until 4) {
                            val idx = r * 4 + c
                            if (idx < roots.size) {
                                val rootCat = roots[idx]
                                val children = OverlaySheetTheme.resolveChildCategories(categories, txType, rootCat.id)
                                val selected = categoryId == rootCat.id || children.any { it.id == categoryId }
                                rowView.addView(
                                    buildCategoryCell(
                                        uiCtx, p, rootCat.name, rootCat.icon, txType,
                                        selected = selected,
                                        hasChildren = children.isNotEmpty(),
                                    ) {
                                        callbacks.onUserInteracted()
                                        hideKeyboard()
                                        if (children.isNotEmpty()) {
                                            if (children.none { it.id == categoryId }) {
                                                categoryId = rootCat.id
                                                categoryName = rootCat.displayName
                                            }
                                            drilledParentId = rootCat.id
                                        } else {
                                            categoryId = rootCat.id
                                            categoryName = rootCat.displayName
                                        }
                                        refreshSummary()
                                        renderCategories()
                                    },
                                )
                            } else {
                                rowView.addView(View(uiCtx).apply {
                                    layoutParams = LinearLayout.LayoutParams(0, 1, 1f)
                                })
                            }
                        }
                        grid.addView(rowView)
                    }
                    scroll.addView(grid)
                    categorySection.addView(scroll)
                } else {
                    // 二级分类细分视图（对齐 QuickEntryCategoryGrid：返回 + 父母类名 + 首格「不细分」）
                    val navRow = LinearLayout(uiCtx).apply {
                        orientation = LinearLayout.HORIZONTAL
                        gravity = Gravity.CENTER_VERTICAL
                        setPadding(0, dp(uiCtx, 2), 0, dp(uiCtx, 6))
                    }
                    navRow.addView(TextView(uiCtx).apply {
                        text = "← 返回"
                        setTextColor(p.text)
                        setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                        typeface = Typeface.DEFAULT_BOLD
                        setPadding(dp(uiCtx, 11), dp(uiCtx, 5), dp(uiCtx, 11), dp(uiCtx, 5))
                        background = pillRect(uiCtx, p.surfaceRaised, p.rimBorder, 99, strokeDp = 0.8f)
                        setOnClickListener {
                            callbacks.onUserInteracted()
                            hideKeyboard()
                            drilledParentId = null
                            renderCategories()
                        }
                    })
                    navRow.addView(TextView(uiCtx).apply {
                        text = "${drilledParent.name} · 选择细分"
                        maxLines = 1
                        ellipsize = TextUtils.TruncateAt.END
                        setTextColor(p.textDim)
                        setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                        typeface = Typeface.DEFAULT_BOLD
                        setPadding(dp(uiCtx, 10), 0, 0, 0)
                    })
                    categorySection.addView(navRow)

                    val children = OverlaySheetTheme.resolveChildCategories(categories, txType, drilledParent.id)
                    val items = mutableListOf(
                        Triple(drilledParent.id, "不细分", drilledParent.icon) to drilledParent.displayName,
                    )
                    for (child in children) {
                        items.add(Triple(child.id, child.name, child.icon ?: drilledParent.icon) to child.displayName)
                    }

                    activeCategoryDefaultMaxPx = childCatDefaultMaxPx
                    activeCategoryMaxPx = if (lastImeBottom > imeThresholdPx) {
                        computeCategoryMaxHeightPx(
                            defaultMaxPx = childCatDefaultMaxPx,
                            fullSheetHeightPx = fullSheetHeightPx,
                            currentCategoryHeightPx = fullCategoryHeightPx,
                            targetImeBottomPx = lastImeBottom,
                            navBottomPx = currentBottomInset,
                            rootHeightPx = root.height,
                            topInsetPx = statusTopInset,
                            minGapPx = minTopGapPx,
                            minCategoryPx = minCategoryHeightPx,
                        )
                    } else {
                        childCatDefaultMaxPx
                    }
                    val scroll = OverlaySubPickers.MaxHeightScrollView(uiCtx, activeCategoryMaxPx).apply {
                        isVerticalScrollBarEnabled = false
                    }
                    activeCategoryScroll = scroll
                    val grid = LinearLayout(uiCtx).apply { orientation = LinearLayout.VERTICAL }
                    val rows = (items.size + 3) / 4
                    for (r in 0 until rows) {
                        val rowView = LinearLayout(uiCtx).apply {
                            orientation = LinearLayout.HORIZONTAL
                            setPadding(0, dp(uiCtx, 4), 0, dp(uiCtx, 6))
                        }
                        for (c in 0 until 4) {
                            val idx = r * 4 + c
                            if (idx < items.size) {
                                val (meta, display) = items[idx]
                                val (cid, label, iconKey) = meta
                                rowView.addView(
                                    buildCategoryCell(
                                        uiCtx, p, label, iconKey, txType,
                                        selected = categoryId == cid,
                                        hasChildren = false,
                                    ) {
                                        callbacks.onUserInteracted()
                                        hideKeyboard()
                                        categoryId = cid
                                        categoryName = display
                                        refreshSummary()
                                        renderCategories()
                                    },
                                )
                            } else {
                                rowView.addView(View(uiCtx).apply {
                                    layoutParams = LinearLayout.LayoutParams(0, 1, 1f)
                                })
                            }
                        }
                        grid.addView(rowView)
                    }
                    scroll.addView(grid)
                    categorySection.addView(scroll)
                }
            }
        }

        // 返回键优先关闭子浮层，其次退回一级分类，最后取消面板。
        root.onBackPressed = {
            when {
                activeSubOverlay != null -> { closeSubOverlay(); true }
                drilledParentId != null -> { drilledParentId = null; renderCategories(); true }
                else -> { hideKeyboard(); callbacks.onCancel(readDraft()); true }
            }
        }

        // 仅通过 GPU translationY 与底裙边联动系统输入法高度，禁止逐帧修改 padding 触发重排。
        fun applyImeTranslation(imeBottomPx: Int) {
            lastImeBottom = imeBottomPx
            val lift = computeImeLiftPx(imeBottomPx, currentBottomInset).toFloat()
            sheet.translationY = -lift
            if (lift > 0f) {
                bottomBleed.visibility = View.VISIBLE
                bottomBleed.translationY = bleedHeightPx.toFloat() - lift
            } else {
                bottomBleed.visibility = View.INVISIBLE
                bottomBleed.translationY = 0f
            }
        }

        // 仅按需温和调整分类滚动区最大高度（绝不隐藏分类），常规屏幕保持默认高度零重排。
        fun applyCategoryHeightForIme(targetImeBottomPx: Int) {
            val targetMax = computeCategoryMaxHeightPx(
                defaultMaxPx = activeCategoryDefaultMaxPx,
                fullSheetHeightPx = fullSheetHeightPx,
                currentCategoryHeightPx = fullCategoryHeightPx,
                targetImeBottomPx = targetImeBottomPx,
                navBottomPx = currentBottomInset,
                rootHeightPx = root.height,
                topInsetPx = statusTopInset,
                minGapPx = minTopGapPx,
                minCategoryPx = minCategoryHeightPx,
            )
            if (targetMax != activeCategoryMaxPx) {
                activeCategoryMaxPx = targetMax
                activeCategoryScroll?.updateMaxHeight(targetMax)
            }
        }

        // API 30+ 注册帧同步 WindowInsetsAnimation.Callback，实现面板随输入法 1:1 丝滑滑升/滑落。
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            root.setWindowInsetsAnimationCallback(
                object : WindowInsetsAnimation.Callback(DISPATCH_MODE_STOP) {
                    override fun onPrepare(animation: WindowInsetsAnimation) {
                        if ((animation.typeMask and WindowInsets.Type.ime()) != 0) {
                            sheet.animate().cancel()
                            imeAnimating = true
                            if (activeCategoryMaxPx == activeCategoryDefaultMaxPx && sheet.height > 0) {
                                fullSheetHeightPx = sheet.height
                                fullCategoryHeightPx = categorySection.height
                            }
                        }
                    }

                    override fun onStart(
                        animation: WindowInsetsAnimation,
                        bounds: WindowInsetsAnimation.Bounds,
                    ): WindowInsetsAnimation.Bounds {
                        if ((animation.typeMask and WindowInsets.Type.ime()) != 0) {
                            val targetIme = bounds.upperBound.bottom
                            if (targetIme > imeThresholdPx) {
                                callbacks.onUserInteracted()
                                if (fullSheetHeightPx == 0 && sheet.height > 0) {
                                    fullSheetHeightPx = sheet.height
                                    fullCategoryHeightPx = categorySection.height
                                }
                                applyCategoryHeightForIme(targetIme)
                            }
                        }
                        return bounds
                    }

                    override fun onProgress(
                        insets: WindowInsets,
                        runningAnimations: MutableList<WindowInsetsAnimation>,
                    ): WindowInsets {
                        val hasIme = runningAnimations.any {
                            (it.typeMask and WindowInsets.Type.ime()) != 0
                        }
                        if (hasIme) {
                            val imeBottom = insets.getInsets(WindowInsets.Type.ime()).bottom
                            applyImeTranslation(imeBottom)
                        }
                        return insets
                    }

                    override fun onEnd(animation: WindowInsetsAnimation) {
                        if ((animation.typeMask and WindowInsets.Type.ime()) != 0) {
                            imeAnimating = false
                            if (lastImeBottom <= imeThresholdPx) {
                                applyCategoryHeightForIme(0)
                            }
                        }
                    }
                },
            )
        }

        // 同步系统导航栏/状态栏与非动画场景下的输入法高度（兼容 API < 30 及瞬时高度切换）。
        root.setOnApplyWindowInsetsListener { _, insets ->
            val navBottom: Int
            val imeBottom: Int
            val nextNavInset: Int
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                navBottom = insets.getInsets(WindowInsets.Type.navigationBars()).bottom
                statusTopInset = insets.getInsets(WindowInsets.Type.statusBars()).top
                imeBottom = insets.getInsets(WindowInsets.Type.ime()).bottom
                // API 30+ 直接采用系统真实手势/三键导航栏高度，禁止用 48dp dimen 强撑多占高度。
                nextNavInset = navBottom
            } else {
                @Suppress("DEPRECATION")
                navBottom = insets.systemWindowInsetBottom
                @Suppress("DEPRECATION")
                statusTopInset = insets.systemWindowInsetTop
                imeBottom = 0
                nextNavInset = maxOf(navBottom, bottomInsetPx)
            }
            if (nextNavInset != currentBottomInset) {
                currentBottomInset = nextNavInset
                sheet.setPadding(
                    dp(uiCtx, 16),
                    dp(uiCtx, 12),
                    dp(uiCtx, 16),
                    dp(uiCtx, 16) + currentBottomInset,
                )
            }
            if (!imeAnimating) {
                if (activeCategoryMaxPx == activeCategoryDefaultMaxPx && sheet.height > 0) {
                    fullSheetHeightPx = sheet.height
                    fullCategoryHeightPx = categorySection.height
                }
                if (imeBottom > imeThresholdPx) {
                    callbacks.onUserInteracted()
                    applyCategoryHeightForIme(imeBottom)
                } else {
                    applyCategoryHeightForIme(0)
                }
                applyImeTranslation(imeBottom)
            }
            insets
        }

        expenseTab.setOnClickListener {
            callbacks.onUserInteracted()
            hideKeyboard()
            if (txType != "expense") {
                txType = "expense"
                drilledParentId = null
                val cur = OverlaySheetTheme.findCategoryById(categories, categoryId)
                if (cur != null && cur.flowType != txType) {
                    categoryId = null; categoryName = null
                }
                refreshSummary(); renderCategories()
            }
        }
        incomeTab.setOnClickListener {
            callbacks.onUserInteracted()
            hideKeyboard()
            if (txType != "income") {
                txType = "income"
                drilledParentId = null
                val cur = OverlaySheetTheme.findCategoryById(categories, categoryId)
                if (cur != null && cur.flowType != txType) {
                    categoryId = null; categoryName = null
                }
                refreshSummary(); renderCategories()
            }
        }
        datePill.setOnClickListener {
            callbacks.onUserInteracted()
            hideKeyboard()
            closeSubOverlay()
            val picker = OverlaySubPickers.buildDateTimePickerOverlay(
                ctx = uiCtx,
                p = p,
                initialMs = occurredAtMs,
                originalBillMs = initialDraft.occurredAtMs,
                bottomInsetPx = currentBottomInset,
                onConfirm = { pickedMs ->
                    occurredAtMs = pickedMs
                    closeSubOverlay()
                    refreshSummary()
                },
                onDismiss = { closeSubOverlay() },
            )
            activeSubOverlay = picker
            root.addView(picker, FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT,
            ))
            picker.bringToFront()
        }
        accountPill.setOnClickListener {
            callbacks.onUserInteracted()
            hideKeyboard()
            closeSubOverlay()
            val picker = OverlaySubPickers.buildAccountPickerOverlay(
                ctx = uiCtx,
                p = p,
                accounts = accounts,
                selectedId = accountId,
                bottomInsetPx = currentBottomInset,
                onSelect = { acc ->
                    accountId = acc.id
                    accountName = acc.name
                    closeSubOverlay()
                    refreshSummary()
                },
                onDismiss = { closeSubOverlay() },
            )
            activeSubOverlay = picker
            root.addView(picker, FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT,
            ))
            picker.bringToFront()
        }

        refreshSummary()
        renderCategories()
        sheet.requestFocus()
        sheet.translationY = dp(uiCtx, 320).toFloat()
        sheet.animate().translationY(0f).setDuration(220L).setInterpolator(DecelerateInterpolator()).start()
        return root
    }

    private fun buildCategoryCell(
        ctx: Context,
        p: SheetPalette,
        label: String,
        iconKey: String?,
        txType: String,
        selected: Boolean,
        hasChildren: Boolean,
        onClick: () -> Unit,
    ): View = LinearLayout(ctx).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER_HORIZONTAL
        layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        setOnClickListener { onClick() }

        val resolvedKey = OverlayIconRegistry.resolveCategoryIconKey(iconKey, label, txType)
        val tone = OverlaySheetTheme.categoryToneColor(resolvedKey, txType, p)
        val iconFrame = FrameLayout(ctx).apply {
            layoutParams = LinearLayout.LayoutParams(dp(ctx, 50), dp(ctx, 50))
        }
        val circleHost = FrameLayout(ctx).apply {
            layoutParams = FrameLayout.LayoutParams(dp(ctx, 48), dp(ctx, 48), Gravity.CENTER)
            background = circleDrawable(
                ctx,
                bg = if (selected) p.primaryContainer else withAlpha(tone, if (p.isDark) 42 else 28),
                stroke = if (selected) p.primary else withAlpha(tone, if (p.isDark) 72 else 52),
                strokeDp = if (selected) 1.7f else 0.85f,
            )
        }
        val glyphPx = dp(ctx, 24)
        circleHost.addView(
            OverlayIconCanvas.buildCategoryGlyphView(ctx, resolvedKey, label, txType, tone),
            FrameLayout.LayoutParams(glyphPx, glyphPx, Gravity.CENTER),
        )
        iconFrame.addView(circleHost)
        if (hasChildren) {
            iconFrame.addView(TextView(ctx).apply {
                text = "›"
                gravity = Gravity.CENTER
                includeFontPadding = false
                setTextColor(p.primaryOnSurface)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                typeface = Typeface.DEFAULT_BOLD
                val sz = dp(ctx, 16)
                layoutParams = FrameLayout.LayoutParams(sz, sz, Gravity.END or Gravity.BOTTOM)
                background = circleDrawable(ctx, p.surfaceFloating, p.rimBorder, strokeDp = 0.7f)
            })
        }
        addView(iconFrame)
        addView(TextView(ctx).apply {
            text = label
            gravity = Gravity.CENTER
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            setTextColor(if (selected) p.primaryOnSurface else p.textDim)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            typeface = if (selected) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
            setPadding(dp(ctx, 2), dp(ctx, 4), dp(ctx, 2), 0)
        })
    }

    private fun makeActionPill(ctx: Context, p: SheetPalette): TextView = TextView(ctx).apply {
        setTextColor(p.text)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
        maxLines = 1
        ellipsize = TextUtils.TruncateAt.END
        setPadding(dp(ctx, 12), dp(ctx, 7), dp(ctx, 12), dp(ctx, 7))
        background = pillRect(ctx, p.surfaceRaised, p.rimBorder, 99, strokeDp = 0.8f)
    }

    private fun formatDateTimeBadge(ms: Long): String {
        val target = Calendar.getInstance().apply { timeInMillis = ms }
        val today = Calendar.getInstance()
        val yesterday = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -1) }
        val hm = SimpleDateFormat("HH:mm", Locale.CHINA).format(Date(ms))
        return when {
            isSameDay(target, today) -> "今天 $hm"
            isSameDay(target, yesterday) -> "昨天 $hm"
            else -> "${SimpleDateFormat("MM-dd", Locale.CHINA).format(Date(ms))} $hm"
        }
    }

    private fun isSameDay(a: Calendar, b: Calendar): Boolean =
        a.get(Calendar.YEAR) == b.get(Calendar.YEAR) && a.get(Calendar.DAY_OF_YEAR) == b.get(Calendar.DAY_OF_YEAR)
}
