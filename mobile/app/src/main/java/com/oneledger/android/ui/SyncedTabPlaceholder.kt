package com.oneledger.android.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.layout.padding
import com.oneledger.android.core.decimal.MoneyFormatter
import com.oneledger.android.core.designsystem.GlassCard
import com.oneledger.android.core.designsystem.OneLedgerThemeTokens
import com.oneledger.android.core.designsystem.PnlColorScheme
import com.oneledger.android.core.security.StoredSession
import com.oneledger.android.ui.navigation.AppDestination
import dev.chrisbanes.haze.HazeState
import java.math.BigDecimal
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
internal fun SyncedTabPlaceholder(
    destination: AppDestination,
    session: StoredSession,
    snapshot: SyncSnapshotUiState,
    syncMessage: String?,
    hazeState: HazeState,
    pnlScheme: PnlColorScheme,
    privacyHidden: Boolean,
    serverUrl: String,
) {
    val palette = OneLedgerThemeTokens.palette
    val baseCurrency = snapshot.dashboard?.data?.baseCurrency ?: session.baseCurrency
    val primaryMetric = resolvePrimaryMetric(destination, snapshot, baseCurrency, privacyHidden)
    val subLine = resolveSubLine(destination, snapshot, privacyHidden, baseCurrency)
    val lastSyncLabel = snapshot.lastSyncedEpochMs?.let { epoch ->
        "本地缓存：" + SimpleDateFormat("MM-dd HH:mm", Locale.getDefault()).format(Date(epoch))
    } ?: "等待首次同步"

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
                    Text(subLine, style = MaterialTheme.typography.bodyMedium, color = palette.mutedForeground)
                    Spacer(Modifier.height(14.dp))
                    Text(primaryMetric, style = MaterialTheme.typography.displaySmall, color = palette.foreground)
                    Spacer(Modifier.height(6.dp))
                    Text(
                        text = buildString {
                            append(lastSyncLabel)
                            if (!syncMessage.isNullOrBlank()) append("  ·  $syncMessage")
                        },
                        style = MaterialTheme.typography.labelMedium,
                        color = palette.accentInk,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Spacer(Modifier.height(2.dp))
                    Text(
                        text = "${session.email}  ·  $serverUrl",
                        style = MaterialTheme.typography.labelMedium,
                        color = palette.mutedForeground,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
        item {
            GlassCard(hazeState = hazeState, modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("离线同步队列与语义色", style = MaterialTheme.typography.titleMedium, color = palette.foreground)
                    Text(
                        text = "待上传流水：${snapshot.pendingOutboxCount} 笔  ·  异常需处理：${snapshot.permanentOutboxErrorCount} 笔",
                        style = MaterialTheme.typography.bodyMedium,
                        color = palette.secondaryForeground,
                    )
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

private fun resolvePrimaryMetric(
    destination: AppDestination,
    snapshot: SyncSnapshotUiState,
    currency: String,
    privacyHidden: Boolean,
): String = when (destination) {
    AppDestination.OVERVIEW -> snapshot.dashboard?.data?.let {
        MoneyFormatter.formatMoney(it.netWorth, currency, privacyHidden = privacyHidden)
    } ?: "—"
    AppDestination.INVESTMENTS -> snapshot.positions?.data?.summary?.let {
        MoneyFormatter.formatMoney(it.totalMarketValue, currency, privacyHidden = privacyHidden)
    } ?: "—"
    AppDestination.LEDGER -> snapshot.expenses?.data?.let {
        MoneyFormatter.formatMoney(it.totalExpense, currency, privacyHidden = privacyHidden)
    } ?: "—"
    AppDestination.TRENDS -> snapshot.trends?.data?.let {
        MoneyFormatter.formatMoney(it.totalPnlInRange, currency, signed = true, privacyHidden = privacyHidden)
    } ?: "—"
}

private fun resolveSubLine(
    destination: AppDestination,
    snapshot: SyncSnapshotUiState,
    privacyHidden: Boolean,
    currency: String,
): String = when (destination) {
    AppDestination.OVERVIEW -> snapshot.dashboard?.data?.let { d ->
        val pnl = MoneyFormatter.formatMoney(d.todayPnl, currency, signed = true, privacyHidden = privacyHidden)
        val accountsCount = snapshot.accounts?.data?.items?.size ?: 0
        "今日盈亏：$pnl  ·  已缓存账户：$accountsCount 个（P2-4 完整看板）"
    } ?: destination.emptyDescription
    AppDestination.INVESTMENTS -> snapshot.positions?.data?.let { p ->
        val futuresCount = snapshot.futures?.data?.totalOpenPositions ?: p.summary.futuresPositionCount
        "现货持仓：${p.items.size} 只  ·  活跃合约：$futuresCount 笔"
    } ?: destination.emptyDescription
    AppDestination.LEDGER -> snapshot.transactions?.data?.let { t ->
        val catsCount = snapshot.categories?.data?.size ?: 0
        "最近已缓存流水：${t.items.size} / ${t.total} 笔  ·  一级分类：$catsCount 组"
    } ?: destination.emptyDescription
    AppDestination.TRENDS -> snapshot.trends?.data?.let { t ->
        "近 30 日快照点：${t.points.size} 个  ·  累计支出：${
            MoneyFormatter.formatMoney(t.totalExpenseInRange, currency, privacyHidden = privacyHidden)
        }"
    } ?: destination.emptyDescription
}

@Composable
private fun TokenPill(label: String, color: Color) {
    Surface(color = color.copy(alpha = 0.14f), shape = RoundedCornerShape(99.dp)) {
        Text(
            text = label,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            color = color,
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
        )
    }
}
