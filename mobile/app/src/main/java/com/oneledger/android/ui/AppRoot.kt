package com.oneledger.android.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.DarkMode
import androidx.compose.material.icons.outlined.LightMode
import androidx.compose.material.icons.outlined.SwapHoriz
import androidx.compose.material.icons.outlined.Visibility
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.oneledger.android.core.decimal.MoneyFormatter
import com.oneledger.android.core.designsystem.GlassCard
import com.oneledger.android.core.designsystem.GlassPillBar
import com.oneledger.android.core.designsystem.OneLedgerThemeTokens
import com.oneledger.android.core.designsystem.PnlColorScheme
import com.oneledger.android.ui.navigation.AppDestination
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.hazeSource
import java.math.BigDecimal

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppRoot(
    darkTheme: Boolean,
    pnlScheme: PnlColorScheme,
    privacyHidden: Boolean,
    serverBaseUrl: String,
    onToggleDarkMode: () -> Unit,
    onTogglePnlScheme: () -> Unit,
    onTogglePrivacy: () -> Unit,
) {
    val palette = OneLedgerThemeTokens.palette
    val hazeState = remember { HazeState() }
    val navController = rememberNavController()
    val backStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = backStackEntry?.destination?.route ?: AppDestination.OVERVIEW.route
    var showQuickEntrySheet by remember { mutableStateOf(false) }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(palette.background),
    ) {
        // Atmosphere canvas marked as Haze blur source for floating liquid-glass chrome
        Canvas(
            modifier = Modifier
                .fillMaxSize()
                .hazeSource(state = hazeState),
        ) {
            drawRect(color = palette.background)
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(palette.atmosphereTopLeft, Color.Transparent),
                    center = Offset(size.width * 0.14f, size.height * 0.08f),
                    radius = size.width * 0.9f,
                ),
                center = Offset(size.width * 0.14f, size.height * 0.08f),
                radius = size.width * 0.9f,
            )
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(palette.atmosphereTopRight, Color.Transparent),
                    center = Offset(size.width * 0.88f, size.height * 0.16f),
                    radius = size.width * 0.85f,
                ),
                center = Offset(size.width * 0.88f, size.height * 0.16f),
                radius = size.width * 0.85f,
            )
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(palette.atmosphereBottom, Color.Transparent),
                    center = Offset(size.width * 0.52f, size.height * 0.92f),
                    radius = size.width * 0.95f,
                ),
                center = Offset(size.width * 0.52f, size.height * 0.92f),
                radius = size.width * 0.95f,
            )
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.statusBars),
        ) {
            TopChromeBar(
                darkTheme = darkTheme,
                pnlScheme = pnlScheme,
                privacyHidden = privacyHidden,
                onToggleDarkMode = onToggleDarkMode,
                onTogglePnlScheme = onTogglePnlScheme,
                onTogglePrivacy = onTogglePrivacy,
            )

            NavHost(
                navController = navController,
                startDestination = AppDestination.OVERVIEW.route,
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth(),
            ) {
                AppDestination.entries.forEach { destination ->
                    composable(destination.route) {
                        PlaceholderTabScreen(
                            destination = destination,
                            hazeState = hazeState,
                            pnlScheme = pnlScheme,
                            privacyHidden = privacyHidden,
                            serverBaseUrl = serverBaseUrl,
                        )
                    }
                }
            }
        }

        // Floating 4 Tab + Center "+" liquid-glass bottom navigation capsule
        Box(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .windowInsetsPadding(WindowInsets.navigationBars)
                .padding(horizontal = 16.dp, vertical = 12.dp),
        ) {
            BottomGlassNavBar(
                hazeState = hazeState,
                currentRoute = currentRoute,
                onSelect = { dest ->
                    navController.navigate(dest.route) {
                        popUpTo(AppDestination.OVERVIEW.route) { saveState = true }
                        launchSingleTop = true
                        restoreState = true
                    }
                },
                onQuickAdd = { showQuickEntrySheet = true },
            )
        }

        if (showQuickEntrySheet) {
            val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
            ModalBottomSheet(
                onDismissRequest = { showQuickEntrySheet = false },
                sheetState = sheetState,
                containerColor = if (palette.isDark) Color(0xFF141720) else Color(0xFFFFFEFE),
                contentColor = palette.foreground,
            ) {
                QuickEntryPlaceholderContent(
                    onClose = { showQuickEntrySheet = false },
                )
            }
        }
    }
}

@Composable
private fun TopChromeBar(
    darkTheme: Boolean,
    pnlScheme: PnlColorScheme,
    privacyHidden: Boolean,
    onToggleDarkMode: () -> Unit,
    onTogglePnlScheme: () -> Unit,
    onTogglePrivacy: () -> Unit,
) {
    val palette = OneLedgerThemeTokens.palette
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = "OneLedger",
            style = MaterialTheme.typography.titleLarge,
            color = palette.foreground,
        )
        Spacer(modifier = Modifier.width(8.dp))
        Surface(
            color = palette.accentSoft,
            shape = RoundedCornerShape(99.dp),
        ) {
            Text(
                text = "Android",
                style = MaterialTheme.typography.labelMedium,
                color = palette.accentInk,
                modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp),
            )
        }
        Spacer(modifier = Modifier.weight(1f))
        IconButton(onClick = onTogglePnlScheme) {
            Icon(
                imageVector = Icons.Outlined.SwapHoriz,
                contentDescription = if (pnlScheme == PnlColorScheme.CN) "切换为绿涨红跌" else "切换为红涨绿跌",
                tint = palette.foreground,
            )
        }
        IconButton(onClick = onTogglePrivacy) {
            Icon(
                imageVector = if (privacyHidden) Icons.Outlined.VisibilityOff else Icons.Outlined.Visibility,
                contentDescription = if (privacyHidden) "显示金额" else "隐藏金额",
                tint = palette.foreground,
            )
        }
        IconButton(onClick = onToggleDarkMode) {
            Icon(
                imageVector = if (darkTheme) Icons.Outlined.LightMode else Icons.Outlined.DarkMode,
                contentDescription = if (darkTheme) "切换亮色" else "切换暗色",
                tint = palette.foreground,
            )
        }
    }
}

@Composable
private fun PlaceholderTabScreen(
    destination: AppDestination,
    hazeState: HazeState,
    pnlScheme: PnlColorScheme,
    privacyHidden: Boolean,
    serverBaseUrl: String,
) {
    val palette = OneLedgerThemeTokens.palette
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 104.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            GlassCard(
                hazeState = hazeState,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Column(modifier = Modifier.padding(20.dp)) {
                    Text(
                        text = destination.emptyTitle,
                        style = MaterialTheme.typography.titleMedium,
                        color = palette.foreground,
                    )
                    Spacer(modifier = Modifier.height(6.dp))
                    Text(
                        text = destination.emptyDescription,
                        style = MaterialTheme.typography.bodyMedium,
                        color = palette.mutedForeground,
                    )
                    Spacer(modifier = Modifier.height(14.dp))
                    val zeroDisplay = MoneyFormatter.formatMoney(
                        value = BigDecimal.ZERO,
                        currency = "CNY",
                        privacyHidden = privacyHidden,
                    )
                    Text(
                        text = zeroDisplay,
                        style = MaterialTheme.typography.displaySmall,
                        color = palette.foreground,
                    )
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(
                        text = if (serverBaseUrl.isBlank()) "服务器：未配置" else "服务器：$serverBaseUrl",
                        style = MaterialTheme.typography.labelMedium,
                        color = palette.mutedForeground,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
        item {
            GlassCard(
                hazeState = hazeState,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Column(
                    modifier = Modifier.padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Text(
                        text = "语义色令牌预览",
                        style = MaterialTheme.typography.titleMedium,
                        color = palette.foreground,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TokenBadge("收入", palette.income)
                        TokenBadge("危险", palette.danger)
                        TokenBadge(if (pnlScheme == PnlColorScheme.CN) "涨(红)" else "涨(绿)", palette.pnlUp)
                        TokenBadge(if (pnlScheme == PnlColorScheme.CN) "跌(绿)" else "跌(红)", palette.pnlDown)
                    }
                    Text(
                        text = "日常收入与系统危险色始终独立于涨跌色方案；切换右上角按钮可实时核验亮/暗与 CN/Global 对比度。",
                        style = MaterialTheme.typography.labelMedium,
                        color = palette.mutedForeground,
                    )
                }
            }
        }
    }
}

@Composable
private fun TokenBadge(label: String, color: Color) {
    Surface(
        color = color.copy(alpha = 0.14f),
        shape = RoundedCornerShape(99.dp),
    ) {
        Text(
            text = label,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            color = color,
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
        )
    }
}

@Composable
private fun BottomGlassNavBar(
    hazeState: HazeState,
    currentRoute: String,
    onSelect: (AppDestination) -> Unit,
    onQuickAdd: () -> Unit,
) {
    val palette = OneLedgerThemeTokens.palette
    GlassPillBar(
        hazeState = hazeState,
        modifier = Modifier
            .fillMaxWidth()
            .height(64.dp),
    ) {
        Row(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = 8.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            NavTabItem(AppDestination.OVERVIEW, currentRoute, onSelect, Modifier.weight(1f))
            NavTabItem(AppDestination.INVESTMENTS, currentRoute, onSelect, Modifier.weight(1f))

            Box(
                modifier = Modifier
                    .size(46.dp)
                    .clip(CircleShape)
                    .background(palette.primary)
                    .clickable(onClick = onQuickAdd),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Outlined.Add,
                    contentDescription = "极速记一笔",
                    tint = palette.primaryForeground,
                    modifier = Modifier.size(26.dp),
                )
            }

            NavTabItem(AppDestination.LEDGER, currentRoute, onSelect, Modifier.weight(1f))
            NavTabItem(AppDestination.TRENDS, currentRoute, onSelect, Modifier.weight(1f))
        }
    }
}

@Composable
private fun NavTabItem(
    destination: AppDestination,
    currentRoute: String,
    onSelect: (AppDestination) -> Unit,
    modifier: Modifier = Modifier,
) {
    val palette = OneLedgerThemeTokens.palette
    val selected = currentRoute == destination.route
    val tint = if (selected) palette.accentInk else palette.mutedForeground

    Column(
        modifier = modifier
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = { onSelect(destination) },
            )
            .padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Icon(
            imageVector = destination.icon,
            contentDescription = destination.label,
            tint = tint,
            modifier = Modifier.size(20.dp),
        )
        Text(
            text = destination.label,
            fontSize = 11.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
            color = tint,
        )
    }
}

@Composable
private fun QuickEntryPlaceholderContent(onClose: () -> Unit) {
    val palette = OneLedgerThemeTokens.palette
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 24.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(
            text = "极速记一笔（占位）",
            style = MaterialTheme.typography.titleMedium,
            color = palette.foreground,
        )
        Text(
            text = "后续迭代接入自绘计算器数字键盘、两级级联分类面板、AI 一句话/截图草稿确认与 Room 离线入队。",
            style = MaterialTheme.typography.bodyMedium,
            color = palette.mutedForeground,
        )
        Spacer(modifier = Modifier.height(6.dp))
        Surface(
            color = palette.primary,
            shape = RoundedCornerShape(99.dp),
            modifier = Modifier
                .fillMaxWidth()
                .height(44.dp)
                .clickable(onClick = onClose),
        ) {
            Box(contentAlignment = Alignment.Center) {
                Text(
                    text = "知道了",
                    color = palette.primaryForeground,
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.SemiBold,
                )
            }
        }
        Spacer(modifier = Modifier.height(16.dp))
    }
}
