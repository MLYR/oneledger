package com.oneledger.oneledger_mobile.autobookkeeping

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 原生底部确认面板纯逻辑单元测试（主题判定、两级分类筛选与多币种隐私格式化）。 */
class OverlaySheetLogicTest {

    @Test
    fun resolveEffectiveDarkFollowsAppThemeBeforeSystem() {
        assertTrue(OverlaySheetTheme.resolveEffectiveDark("dark", systemIsDark = false))
        assertFalse(OverlaySheetTheme.resolveEffectiveDark("light", systemIsDark = true))
        assertTrue(OverlaySheetTheme.resolveEffectiveDark("system", systemIsDark = true))
        assertFalse(OverlaySheetTheme.resolveEffectiveDark("system", systemIsDark = false))
        assertTrue(OverlaySheetTheme.resolveEffectiveDark(null, systemIsDark = true))
    }

    @Test
    fun resolvesTwoLevelCategoriesByFlowTypeAndFrequency() {
        val cats = listOf(
            CategorySnapshot("p_food", null, "餐饮美食", "餐饮美食", "expense", txCount = 10, icon = "fork-spoon"),
            CategorySnapshot("p_trans", null, "交通出行", "交通出行", "expense", txCount = 20, icon = "subway"),
            CategorySnapshot("c_coffee", "p_food", "咖啡", "餐饮美食 / 咖啡", "expense", txCount = 8, icon = "coffee"),
            CategorySnapshot("c_noodle", "p_food", "面馆", "餐饮美食 / 面馆", "expense", txCount = 12, icon = "fork-spoon"),
            CategorySnapshot("p_salary", null, "工资", "工资", "income", txCount = 5, icon = "wallet"),
        )

        val expRoots = OverlaySheetTheme.resolveRootCategories(cats, "expense")
        assertEquals(listOf("p_trans", "p_food"), expRoots.map { it.id })

        val foodChildren = OverlaySheetTheme.resolveChildCategories(cats, "expense", "p_food")
        assertEquals(listOf("c_noodle", "c_coffee"), foodChildren.map { it.id })

        val incRoots = OverlaySheetTheme.resolveRootCategories(cats, "income")
        assertEquals(listOf("p_salary"), incRoots.map { it.id })

        assertEquals("餐饮美食 / 咖啡", OverlaySheetTheme.findCategoryById(cats, "c_coffee")?.displayName)
        assertNull(OverlaySheetTheme.findCategoryById(cats, "missing"))
    }

    @Test
    fun formatsCurrencyWithSymbolAndPrivacyMaskWithoutDouble() {
        assertEquals("¥1,234.56", AutoTextSanitizer.formatCurrencyWithSymbol("1234.56", "CNY"))
        assertEquals("-$98.50", AutoTextSanitizer.formatCurrencyWithSymbol("-98.5", "USD"))
        assertEquals("HK$500.00", AutoTextSanitizer.formatCurrencyWithSymbol("500", "HKD"))
        assertEquals("€12.35", AutoTextSanitizer.formatCurrencyWithSymbol("12.345", "EUR"))
        assertEquals("£0.00", AutoTextSanitizer.formatCurrencyWithSymbol("invalid", "GBP"))
        // 隐私模式严禁泄露负号
        assertEquals("¥****", AutoTextSanitizer.formatCurrencyWithSymbol("-888.88", "CNY", privacyMode = true))
        assertEquals("$****", AutoTextSanitizer.formatCurrencyWithSymbol("-10.00", "USD", privacyMode = true))
    }

    @Test
    fun computesImeLiftAndPreservesScrollableCategories() {
        // 过滤底部导航栏重叠且绝不返回负值。
        assertEquals(0, BottomConfirmSheetBuilder.computeImeLiftPx(imeBottomPx = 0, navBottomPx = 96))
        assertEquals(0, BottomConfirmSheetBuilder.computeImeLiftPx(imeBottomPx = 80, navBottomPx = 96))
        assertEquals(704, BottomConfirmSheetBuilder.computeImeLiftPx(imeBottomPx = 800, navBottomPx = 96))

        // 常规手势导航真机屏（780dp 屏高，20dp 手势条，300dp 输入法，按 3px/dp 估算）：保留完整默认高度零压缩。
        assertEquals(
            564,
            BottomConfirmSheetBuilder.computeCategoryMaxHeightPx(
                defaultMaxPx = 564,
                fullSheetHeightPx = 1260,
                currentCategoryHeightPx = 564,
                targetImeBottomPx = 900,
                navBottomPx = 60,
                rootHeightPx = 2340,
                topInsetPx = 108,
                minGapPx = 36,
                minCategoryPx = 258,
            ),
        )
        // 略紧凑屏：按实际可用空间温和收紧滚动最大高度（不隐藏分类）。
        assertEquals(
            410,
            BottomConfirmSheetBuilder.computeCategoryMaxHeightPx(
                defaultMaxPx = 564,
                fullSheetHeightPx = 1260,
                currentCategoryHeightPx = 564,
                targetImeBottomPx = 960,
                navBottomPx = 60,
                rootHeightPx = 2150,
                topInsetPx = 108,
                minGapPx = 36,
                minCategoryPx = 258,
            ),
        )
        // 极矮屏：仍保底返回最小可滚动高度（至少保留 1 行分类），绝不归零隐藏。
        assertEquals(
            258,
            BottomConfirmSheetBuilder.computeCategoryMaxHeightPx(
                defaultMaxPx = 564,
                fullSheetHeightPx = 1260,
                currentCategoryHeightPx = 564,
                targetImeBottomPx = 1000,
                navBottomPx = 60,
                rootHeightPx = 1650,
                topInsetPx = 108,
                minGapPx = 36,
                minCategoryPx = 258,
            ),
        )
        // 输入法收起时立即恢复默认最大高度。
        assertEquals(
            564,
            BottomConfirmSheetBuilder.computeCategoryMaxHeightPx(
                defaultMaxPx = 564,
                fullSheetHeightPx = 1260,
                currentCategoryHeightPx = 564,
                targetImeBottomPx = 0,
                navBottomPx = 60,
                rootHeightPx = 1650,
                topInsetPx = 108,
                minGapPx = 36,
                minCategoryPx = 258,
            ),
        )
    }

    @Test
    fun resolvesAllDirectionCCategoryAndAccountGlyphs() {
        assertEquals(50, OverlayIconRegistry.categoryGlyphs.size)
        assertEquals(8, OverlayIconRegistry.accountGlyphs.size)
        assertEquals("breakfast", OverlayIconRegistry.resolveCategoryIconKey("fork-spoon", "早餐"))
        assertEquals("coffee", OverlayIconRegistry.resolveCategoryIconKey("fork-spoon", "咖啡饮品"))
        assertEquals("car", OverlayIconRegistry.resolveCategoryIconKey("subway", "打车"))
        assertEquals("haircut", OverlayIconRegistry.resolveCategoryIconKey("home", "理发"))
        assertEquals("smoke", OverlayIconRegistry.resolveCategoryIconKey("shopping", "烟"))
        assertEquals("snack", OverlayIconRegistry.resolveCategoryIconKey("shopping", "零食"))
        assertEquals("fruit", OverlayIconRegistry.resolveCategoryIconKey("fork-spoon", "水果"))
        assertEquals("esports", OverlayIconRegistry.resolveCategoryIconKey("game-ps", "游戏"))
        assertEquals("dividend", OverlayIconRegistry.resolveCategoryIconKey("chart-line", "股票分红"))
        // 全部矢量定义必须包含至少一条描边路径，确保原生浮卡无空图标。
        assertTrue(OverlayIconRegistry.categoryGlyphs.values.all { it.strokes.isNotEmpty() })
        assertTrue(OverlayIconRegistry.accountGlyphs.values.all { it.strokes.isNotEmpty() })
    }
}
