package com.oneledger.android.core.designsystem

import android.app.Activity
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat

val LocalOneLedgerPalette = staticCompositionLocalOf {
    OneLedgerColors.palette(darkTheme = false, pnlScheme = PnlColorScheme.CN)
}

val LocalPrivacyMode = staticCompositionLocalOf { false }

private val OneLedgerTypography = Typography(
    displaySmall = TextStyle(
        fontSize = 32.sp,
        lineHeight = 38.sp,
        fontWeight = FontWeight.Bold,
        fontFeatureSettings = "tnum",
    ),
    titleLarge = TextStyle(
        fontSize = 20.sp,
        lineHeight = 26.sp,
        fontWeight = FontWeight.SemiBold,
    ),
    titleMedium = TextStyle(
        fontSize = 16.sp,
        lineHeight = 22.sp,
        fontWeight = FontWeight.SemiBold,
    ),
    bodyMedium = TextStyle(
        fontSize = 14.sp,
        lineHeight = 20.sp,
        fontWeight = FontWeight.Normal,
    ),
    labelMedium = TextStyle(
        fontSize = 12.sp,
        lineHeight = 16.sp,
        fontWeight = FontWeight.Medium,
    ),
)

@Composable
fun OneLedgerTheme(
    darkTheme: Boolean,
    pnlScheme: PnlColorScheme = PnlColorScheme.CN,
    privacyHidden: Boolean = false,
    content: @Composable () -> Unit,
) {
    val palette = OneLedgerColors.palette(darkTheme = darkTheme, pnlScheme = pnlScheme)
    val materialColors = if (darkTheme) {
        darkColorScheme(
            primary = palette.primary,
            onPrimary = palette.primaryForeground,
            background = palette.background,
            onBackground = palette.foreground,
            surface = palette.surface,
            onSurface = palette.foreground,
            surfaceVariant = palette.surfaceSubtle,
            onSurfaceVariant = palette.mutedForeground,
            outline = palette.borderStrong,
            error = palette.danger,
        )
    } else {
        lightColorScheme(
            primary = palette.primary,
            onPrimary = palette.primaryForeground,
            background = palette.background,
            onBackground = palette.foreground,
            surface = palette.surface,
            onSurface = palette.foreground,
            surfaceVariant = palette.surfaceSubtle,
            onSurfaceVariant = palette.mutedForeground,
            outline = palette.borderStrong,
            error = palette.danger,
        )
    }

    val view = LocalView.current
    if (!view.isInEditMode) {
        SideEffect {
            val window = (view.context as? Activity)?.window ?: return@SideEffect
            val insetsController = WindowCompat.getInsetsController(window, view)
            insetsController.isAppearanceLightStatusBars = !darkTheme
            insetsController.isAppearanceLightNavigationBars = !darkTheme
        }
    }

    CompositionLocalProvider(
        LocalOneLedgerPalette provides palette,
        LocalPrivacyMode provides privacyHidden,
    ) {
        MaterialTheme(
            colorScheme = materialColors,
            typography = OneLedgerTypography,
            content = content,
        )
    }
}

object OneLedgerThemeTokens {
    val palette: OneLedgerPalette
        @Composable get() = LocalOneLedgerPalette.current

    val privacyHidden: Boolean
        @Composable get() = LocalPrivacyMode.current
}
