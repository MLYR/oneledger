package com.oneledger.android.ui.navigation

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.ReceiptLong
import androidx.compose.material.icons.outlined.TrendingUp
import androidx.compose.ui.graphics.vector.ImageVector

enum class AppDestination(
    val route: String,
    val label: String,
    val icon: ImageVector,
    val emptyTitle: String,
    val emptyDescription: String,
) {
    OVERVIEW(
        route = "overview",
        label = "总览",
        icon = Icons.Outlined.Home,
        emptyTitle = "资产总览待连接",
        emptyDescription = "连接自托管后端并登录后展示真实净资产、昨日已结算与今日实时盈亏。本骨架不包含任何示例假数据。",
    ),
    INVESTMENTS(
        route = "investments",
        label = "投资",
        icon = Icons.Outlined.TrendingUp,
        emptyTitle = "投资持仓待连接",
        emptyDescription = "接入 /api/v1/positions 与 /api/v1/exchanges/futures 后展示 A/港/美/QDII（含估徽标）及加密现货合约。",
    ),
    LEDGER(
        route = "ledger",
        label = "账本",
        icon = Icons.Outlined.ReceiptLong,
        emptyTitle = "消费账本与离线队列",
        emptyDescription = "后续接入两级分类流水、Room 离线记账队列与双监听支付全自动静默记账（含 15 秒滑动去重与一键撤回）。",
    ),
    TRENDS(
        route = "trends",
        label = "统计",
        icon = Icons.Outlined.BarChart,
        emptyTitle = "统计分析待连接",
        emptyDescription = "后续通过 Vico 绘制净资产曲线与每日双向盈亏柱图，并通过 Canvas 自绘收益日历与大类占比环形图。",
    ),
}
