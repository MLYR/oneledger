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
import androidx.compose.material.icons.outlined.Shield
import androidx.compose.material.icons.outlined.SwapHoriz
import androidx.compose.material.icons.outlined.Visibility
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.CircularProgressIndicator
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
import com.oneledger.android.core.security.AuthSessionState
import com.oneledger.android.core.security.StoredSession
import com.oneledger.android.feature.auth.BiometricLockOverlay
import com.oneledger.android.feature.auth.LoginScreen
import com.oneledger.android.feature.auth.LoginUiState
import com.oneledger.android.feature.auth.SecuritySettingsSheetContent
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
    biometricAvailable: Boolean,
    biometricLockEnabled: Boolean,
    sessionState: AuthSessionState,
    loginUiState: LoginUiState,
    isLocked: Boolean,
    lockError: String?,
    currentServerUrl: String,
    onToggleDarkMode: () -> Unit,
    onTogglePnlScheme: () -> Unit,
    onTogglePrivacy: () -> Unit,
    onToggleBiometricLock: (Boolean) -> Unit,
    onPromptBiometricUnlock: () -> Unit,
    onServerUrlChange: (String) -> Unit,
    onTestServer: () -> Unit,
    onEmailChange: (String) -> Unit,
    onPasswordChange: (String) -> Unit,
    onTotpCodeChange: (String) -> Unit,
    onSubmitLogin: () -> Unit,
    onSubmitTotp: () -> Unit,
    onCancelTotp: () -> Unit,
    onLogout: () -> Unit,
) {
    val palette = OneLedgerThemeTokens.palette
    val hazeState = remember { HazeState() }

    Box(modifier = Modifier.fillMaxSize().background(palette.background)) {
        AtmosphereBackdrop(hazeState = hazeState)

        when (sessionState) {
            AuthSessionState.Loading -> Box(Modifier.fillMaxSize(), Alignment.Center) {
                CircularProgressIndicator(color = palette.primary)
            }
            AuthSessionState.Unauthenticated -> LoginScreen(
                uiState = loginUiState,
                hazeState = hazeState,
                darkTheme = darkTheme,
                onToggleDarkMode = onToggleDarkMode,
                onServerUrlChange = onServerUrlChange,
                onTestServer = onTestServer,
                onEmailChange = onEmailChange,
                onPasswordChange = onPasswordChange,
                onTotpCodeChange = onTotpCodeChange,
                onSubmitLogin = onSubmitLogin,
                onSubmitTotp = onSubmitTotp,
                onCancelTotp = onCancelTotp,
            )
            is AuthSessionState.Authenticated -> AuthenticatedShell(
                session = sessionState.session,
                hazeState = hazeState,
                darkTheme = darkTheme,
                pnlScheme = pnlScheme,
                privacyHidden = privacyHidden,
                biometricAvailable = biometricAvailable,
                biometricLockEnabled = biometricLockEnabled,
                currentServerUrl = currentServerUrl,
                onToggleDarkMode = onToggleDarkMode,
                onTogglePnlScheme = onTogglePnlScheme,
                onTogglePrivacy = onTogglePrivacy,
                onToggleBiometricLock = onToggleBiometricLock,
                onLogout = onLogout,
            )
        }

        if (isLocked && sessionState is AuthSessionState.Authenticated) {
            BiometricLockOverlay(
                hazeState = hazeState,
                errorMessage = lockError,
                onUnlockClick = onPromptBiometricUnlock,
                onLogoutClick = onLogout,
            )
        }
    }
}

@Composable
private fun AtmosphereBackdrop(hazeState: HazeState) {
    val palette = OneLedgerThemeTokens.palette
    Canvas(modifier = Modifier.fillMaxSize().hazeSource(state = hazeState)) {
        drawRect(color = palette.background)
        val spots = listOf(
            Triple(Offset(size.width * 0.14f, size.height * 0.08f), size.width * 0.9f, palette.atmosphereTopLeft),
            Triple(Offset(size.width * 0.88f, size.height * 0.16f), size.width * 0.85f, palette.atmosphereTopRight),
            Triple(Offset(size.width * 0.52f, size.height * 0.92f), size.width * 0.95f, palette.atmosphereBottom),
        )
        spots.forEach { (center, radius, color) ->
            drawCircle(
                brush = Brush.radialGradient(listOf(color, Color.Transparent), center, radius),
                center = center,
                radius = radius,
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AuthenticatedShell(
    session: StoredSession,
    hazeState: HazeState,
    darkTheme: Boolean,
    pnlScheme: PnlColorScheme,
    privacyHidden: Boolean,
    biometricAvailable: Boolean,
    biometricLockEnabled: Boolean,
    currentServerUrl: String,
    onToggleDarkMode: () -> Unit,
    onTogglePnlScheme: () -> Unit,
    onTogglePrivacy: () -> Unit,
    onToggleBiometricLock: (Boolean) -> Unit,
    onLogout: () -> Unit,
) {
    val palette = OneLedgerThemeTokens.palette
    val navController = rememberNavController()
    val backStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = backStackEntry?.destination?.route ?: AppDestination.OVERVIEW.route
    var showQuickEntry by remember { mutableStateOf(false) }
    var showSecuritySheet by remember { mutableStateOf(false) }

    Box(modifier = Modifier.fillMaxSize()) {
        Column(modifier = Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.statusBars)) {
            Row(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("OneLedger", style = MaterialTheme.typography.titleLarge, color = palette.foreground)
                Spacer(Modifier.weight(1f))
                IconButton(onClick = onTogglePnlScheme) {
                    Icon(Icons.Outlined.SwapHoriz, if (pnlScheme == PnlColorScheme.CN) "切换绿涨红跌" else "切换红涨绿跌", tint = palette.foreground)
                }
                IconButton(onClick = onTogglePrivacy) {
                    Icon(if (privacyHidden) Icons.Outlined.VisibilityOff else Icons.Outlined.Visibility, if (privacyHidden) "显示金额" else "隐藏金额", tint = palette.foreground)
                }
                IconButton(onClick = onToggleDarkMode) {
                    Icon(if (darkTheme) Icons.Outlined.LightMode else Icons.Outlined.DarkMode, if (darkTheme) "切换亮色" else "切换暗色", tint = palette.foreground)
                }
                IconButton(onClick = { showSecuritySheet = true }) {
                    Icon(Icons.Outlined.Shield, "账号与安全", tint = palette.foreground)
                }
            }
            NavHost(
                navController = navController,
                startDestination = AppDestination.OVERVIEW.route,
                modifier = Modifier.weight(1f).fillMaxWidth(),
            ) {
                AppDestination.entries.forEach { dest ->
                    composable(dest.route) {
                        TabPlaceholder(dest, session, hazeState, pnlScheme, privacyHidden, currentServerUrl)
                    }
                }
            }
        }

        Box(
            modifier = Modifier.align(Alignment.BottomCenter).windowInsetsPadding(WindowInsets.navigationBars)
                .padding(horizontal = 16.dp, vertical = 12.dp),
        ) {
            GlassPillBar(hazeState = hazeState, modifier = Modifier.fillMaxWidth().height(64.dp)) {
                Row(
                    modifier = Modifier.fillMaxSize().padding(horizontal = 8.dp),
                    horizontalArrangement = Arrangement.SpaceEvenly,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    NavTabItem(AppDestination.OVERVIEW, currentRoute, { navController.navigateTab(it.route) }, Modifier.weight(1f))
                    NavTabItem(AppDestination.INVESTMENTS, currentRoute, { navController.navigateTab(it.route) }, Modifier.weight(1f))
                    Box(
                        modifier = Modifier.size(46.dp).clip(CircleShape).background(palette.primary)
                            .clickable { showQuickEntry = true },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Outlined.Add, "极速记一笔", tint = palette.primaryForeground, modifier = Modifier.size(26.dp))
                    }
                    NavTabItem(AppDestination.LEDGER, currentRoute, { navController.navigateTab(it.route) }, Modifier.weight(1f))
                    NavTabItem(AppDestination.TRENDS, currentRoute, { navController.navigateTab(it.route) }, Modifier.weight(1f))
                }
            }
        }

        val sheetBg = if (palette.isDark) Color(0xFF141720) else Color(0xFFFFFEFE)
        if (showQuickEntry) {
            ModalBottomSheet(onDismissRequest = { showQuickEntry = false }, sheetState = rememberModalBottomSheetState(true), containerColor = sheetBg, contentColor = palette.foreground) {
                Column(Modifier.fillMaxWidth().padding(24.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("极速记一笔（占位）", style = MaterialTheme.typography.titleMedium, color = palette.foreground)
                    Text("后续迭代接入自绘计算器数字键盘、两级级联分类面板与 Room 离线入队。", style = MaterialTheme.typography.bodyMedium, color = palette.mutedForeground)
                    Spacer(Modifier.height(12.dp))
                }
            }
        }
        if (showSecuritySheet) {
            ModalBottomSheet(onDismissRequest = { showSecuritySheet = false }, sheetState = rememberModalBottomSheetState(true), containerColor = sheetBg, contentColor = palette.foreground) {
                SecuritySettingsSheetContent(
                    session = session,
                    serverUrl = currentServerUrl,
                    biometricAvailable = biometricAvailable,
                    biometricLockEnabled = biometricLockEnabled,
                    onToggleBiometricLock = onToggleBiometricLock,
                    onLogout = { showSecuritySheet = false; onLogout() },
                )
            }
        }
    }
}

private fun androidx.navigation.NavHostController.navigateTab(route: String) {
    navigate(route) {
        popUpTo(AppDestination.OVERVIEW.route) { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
}

@Composable
private fun TabPlaceholder(
    destination: AppDestination,
    session: StoredSession,
    hazeState: HazeState,
    pnlScheme: PnlColorScheme,
    privacyHidden: Boolean,
    serverUrl: String,
) {
    val palette = OneLedgerThemeTokens.palette
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 104.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            GlassCard(hazeState = hazeState, modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.padding(20.dp)) {
                    Text(destination.emptyTitle, style = MaterialTheme.typography.titleMedium, color = palette.foreground)
                    Spacer(Modifier.height(6.dp))
                    Text(destination.emptyDescription, style = MaterialTheme.typography.bodyMedium, color = palette.mutedForeground)
                    Spacer(Modifier.height(14.dp))
                    Text(MoneyFormatter.formatMoney(BigDecimal.ZERO, session.baseCurrency, privacyHidden = privacyHidden), style = MaterialTheme.typography.displaySmall, color = palette.foreground)
                    Spacer(Modifier.height(4.dp))
                    Text("${session.email}  ·  $serverUrl", style = MaterialTheme.typography.labelMedium, color = palette.mutedForeground, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        item {
            GlassCard(hazeState = hazeState, modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("语义色令牌预览", style = MaterialTheme.typography.titleMedium, color = palette.foreground)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TokenPill("收入", palette.income)
                        TokenPill("危险", palette.danger)
                        TokenPill(if (pnlScheme == PnlColorScheme.CN) "涨(红)" else "涨(绿)", palette.pnlUp)
                        TokenPill(if (pnlScheme == PnlColorScheme.CN) "跌(绿)" else "跌(红)", palette.pnlDown)
                    }
                }
            }
        }
    }
}

@Composable
private fun TokenPill(label: String, color: Color) {
    Surface(color = color.copy(alpha = 0.14f), shape = RoundedCornerShape(99.dp)) {
        Text(label, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = color, modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp))
    }
}

@Composable
private fun NavTabItem(dest: AppDestination, currentRoute: String, onSelect: (AppDestination) -> Unit, modifier: Modifier = Modifier) {
    val palette = OneLedgerThemeTokens.palette
    val selected = currentRoute == dest.route
    val tint = if (selected) palette.accentInk else palette.mutedForeground
    Column(
        modifier = modifier.clickable(remember { MutableInteractionSource() }, null) { onSelect(dest) }.padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Icon(dest.icon, dest.label, tint = tint, modifier = Modifier.size(20.dp))
        Text(dest.label, fontSize = 11.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal, color = tint)
    }
}
