package com.oneledger.android.core.designsystem

import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color

enum class PnlColorScheme {
    CN,
    GLOBAL,
}

@Immutable
data class OneLedgerPalette(
    val isDark: Boolean,
    val background: Color,
    val atmosphereTopLeft: Color,
    val atmosphereTopRight: Color,
    val atmosphereBottom: Color,
    val surface: Color,
    val surfaceSubtle: Color,
    val surfaceHover: Color,
    val foreground: Color,
    val secondaryForeground: Color,
    val mutedForeground: Color,
    val border: Color,
    val borderStrong: Color,
    val primary: Color,
    val primaryForeground: Color,
    val accentInk: Color,
    val accentSoft: Color,
    val accentBorder: Color,
    val danger: Color,
    val dangerSoft: Color,
    val success: Color,
    val successSoft: Color,
    val income: Color,
    val warning: Color,
    val warningSoft: Color,
    val pnlUp: Color,
    val pnlUpSoft: Color,
    val pnlDown: Color,
    val pnlDownSoft: Color,
    val chart1: Color,
    val chart2: Color,
    val chart3: Color,
    val chart4: Color,
    val chart5: Color,
    val chart6: Color,
    val glassHighlight: Color,
    val glassTint: Color,
)

/**
 * 1:1 semantic color mirror of `frontend/src/app/globals.css` (Happy Hues #1 x Liquid Glass).
 * System colors (danger / success / income) remain completely independent from PnlColorScheme.
 */
object OneLedgerColors {
    private val Aqua = Color(0xFF4FC4CF)
    private val Purple = Color(0xFF994FF3)
    private val Gold = Color(0xFFFBDD74)

    fun palette(darkTheme: Boolean, pnlScheme: PnlColorScheme): OneLedgerPalette {
        val pnlUp: Color
        val pnlUpSoft: Color
        val pnlDown: Color
        val pnlDownSoft: Color

        if (darkTheme) {
            val red = Color(0xFFF87171)
            val redSoft = red.copy(alpha = 0.14f)
            val green = Color(0xFF4ADE80)
            val greenSoft = green.copy(alpha = 0.14f)
            if (pnlScheme == PnlColorScheme.CN) {
                pnlUp = red; pnlUpSoft = redSoft; pnlDown = green; pnlDownSoft = greenSoft
            } else {
                pnlUp = green; pnlUpSoft = greenSoft; pnlDown = red; pnlDownSoft = redSoft
            }
            return OneLedgerPalette(
                isDark = true,
                background = Color(0xFF090A0D),
                atmosphereTopLeft = Aqua.copy(alpha = 0.16f),
                atmosphereTopRight = Purple.copy(alpha = 0.15f),
                atmosphereBottom = Gold.copy(alpha = 0.06f),
                surface = Color(0xFF101218).copy(alpha = 0.78f),
                surfaceSubtle = Color.White.copy(alpha = 0.04f),
                surfaceHover = Color.White.copy(alpha = 0.075f),
                foreground = Color(0xFFF8FAFC),
                secondaryForeground = Color(0xFFD1D5DF),
                mutedForeground = Color(0xFF8F96A6),
                border = Color.White.copy(alpha = 0.11f),
                borderStrong = Color.White.copy(alpha = 0.18f),
                primary = Aqua,
                primaryForeground = Color(0xFF090A0D),
                accentInk = Color(0xFF72DCE6),
                accentSoft = Aqua.copy(alpha = 0.14f),
                accentBorder = Aqua.copy(alpha = 0.38f),
                danger = Color(0xFFF87171),
                dangerSoft = Color(0xFFF87171).copy(alpha = 0.14f),
                success = Color(0xFF4ADE80),
                successSoft = Color(0xFF4ADE80).copy(alpha = 0.14f),
                income = Color(0xFF2DD4BF),
                warning = Gold,
                warningSoft = Gold.copy(alpha = 0.14f),
                pnlUp = pnlUp,
                pnlUpSoft = pnlUpSoft,
                pnlDown = pnlDown,
                pnlDownSoft = pnlDownSoft,
                chart1 = Color(0xFF4FC4CF),
                chart2 = Color(0xFFA393F5),
                chart3 = Color(0xFFE8BE5A),
                chart4 = Color(0xFF78A5F0),
                chart5 = Color(0xFFA89BB8),
                chart6 = Color(0xFFA78BFA),
                glassHighlight = Color.White.copy(alpha = 0.24f),
                glassTint = Color(0xFF101218).copy(alpha = 0.72f),
            )
        } else {
            val red = Color(0xFFDC2626)
            val redSoft = red.copy(alpha = 0.10f)
            val green = Color(0xFF15803D)
            val greenSoft = green.copy(alpha = 0.10f)
            if (pnlScheme == PnlColorScheme.CN) {
                pnlUp = red; pnlUpSoft = redSoft; pnlDown = green; pnlDownSoft = greenSoft
            } else {
                pnlUp = green; pnlUpSoft = greenSoft; pnlDown = red; pnlDownSoft = redSoft
            }
            return OneLedgerPalette(
                isDark = false,
                background = Color(0xFFF6EFEF),
                atmosphereTopLeft = Aqua.copy(alpha = 0.22f),
                atmosphereTopRight = Purple.copy(alpha = 0.14f),
                atmosphereBottom = Gold.copy(alpha = 0.24f),
                surface = Color(0xFFFFFFFE).copy(alpha = 0.68f),
                surfaceSubtle = Color(0xFFF2EEF5).copy(alpha = 0.62f),
                surfaceHover = Color(0xFFFFFFFE).copy(alpha = 0.86f),
                foreground = Color(0xFF181818),
                secondaryForeground = Color(0xFF2E2E2E),
                mutedForeground = Color(0xFF5C5858),
                border = Color.White.copy(alpha = 0.88f),
                borderStrong = Color(0xFF181818).copy(alpha = 0.14f),
                primary = Aqua,
                primaryForeground = Color(0xFF181818),
                accentInk = Color(0xFF0F6F78),
                accentSoft = Aqua.copy(alpha = 0.16f),
                accentBorder = Aqua.copy(alpha = 0.46f),
                danger = Color(0xFFD92D20),
                dangerSoft = Color(0xFFD92D20).copy(alpha = 0.10f),
                success = Color(0xFF15803D),
                successSoft = Color(0xFF15803D).copy(alpha = 0.10f),
                income = Color(0xFF0F766E),
                warning = Color(0xFF92400E),
                warningSoft = Gold.copy(alpha = 0.38f),
                pnlUp = pnlUp,
                pnlUpSoft = pnlUpSoft,
                pnlDown = pnlDown,
                pnlDownSoft = pnlDownSoft,
                chart1 = Color(0xFF2BA8B5),
                chart2 = Color(0xFF7C6AE6),
                chart3 = Color(0xFFD49B35),
                chart4 = Color(0xFF4F7FD9),
                chart5 = Color(0xFF8C7A9B),
                chart6 = Color(0xFF7C3AED),
                glassHighlight = Color.White.copy(alpha = 0.94f),
                glassTint = Color(0xFFFFFFFE).copy(alpha = 0.64f),
            )
        }
    }
}
