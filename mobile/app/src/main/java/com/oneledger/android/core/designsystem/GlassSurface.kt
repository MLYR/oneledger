package com.oneledger.android.core.designsystem

import android.os.Build
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.HazeStyle
import dev.chrisbanes.haze.HazeTint
import dev.chrisbanes.haze.hazeEffect

/**
 * Liquid glass card surface backed by Haze real-time RenderEffect blur on Android 12+ (API 31+),
 * falling back cleanly to translucent glass tint + specular rim border on API 26–30.
 */
@Composable
fun GlassCard(
    hazeState: HazeState,
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(18.dp),
    blurRadius: Dp = 14.dp,
    content: @Composable BoxScope.() -> Unit,
) {
    val palette = OneLedgerThemeTokens.palette
    val borderBrush = Brush.verticalGradient(
        colors = listOf(palette.glassHighlight, palette.border),
    )

    val surfaceModifier = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        modifier
            .clip(shape)
            .hazeEffect(
                state = hazeState,
                style = HazeStyle(
                    backgroundColor = palette.background,
                    tint = HazeTint(palette.glassTint),
                    blurRadius = blurRadius,
                ),
            )
            .border(BorderStroke(1.dp, borderBrush), shape)
    } else {
        modifier
            .clip(shape)
            .background(palette.surface, shape)
            .border(BorderStroke(1.dp, borderBrush), shape)
    }

    Box(modifier = surfaceModifier, content = content)
}

@Composable
fun GlassPillBar(
    hazeState: HazeState,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit,
) {
    GlassCard(
        hazeState = hazeState,
        modifier = modifier,
        shape = RoundedCornerShape(32.dp),
        blurRadius = 20.dp,
        content = content,
    )
}
