"use client";
// 投资周期统计指标带与可排序汇总表：展示日/周/月/年维度的总盈亏及股/基/加密拆解。

import { ArrowDownUp } from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import type {
  InvestmentPeriodAnalytics,
  PeriodSummaryItem,
  TrendPointOut,
} from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatSignedMaskedMoney } from "@/lib/format";

export type PeriodSortCol =
  | "period"
  | "trading_days"
  | "total_pnl"
  | "stock_pnl"
  | "fund_pnl"
  | "crypto_pnl"
  | "win_rate";

interface DayStripStats {
  totStr: string;
  avgStr: string;
  gains: number;
  losses: number;
  activeDays: number;
  winPct: string;
  best: TrendPointOut | null;
  worst: TrendPointOut | null;
}

// 周期汇总 KPI 指标带：按日视图呈 4 格核心指标，周/月/年视图呈 5 格最新周期资产拆解。
export function InvestmentPeriodKpiStrip({
  period,
  dimName,
  dayStats,
  analytics,
  latestBucket,
  baseCurrency,
  privacyHidden,
}: {
  period: "day" | "week" | "month" | "year";
  dimName: string;
  dayStats: DayStripStats;
  analytics?: InvestmentPeriodAnalytics;
  latestBucket: PeriodSummaryItem | null;
  baseCurrency: string;
  privacyHidden: boolean;
}) {
  return (
    <div
      className={`grid grid-cols-1 divide-y divide-border overflow-hidden rounded-[var(--radius)] border border-border bg-surface-subtle/50 sm:grid-cols-2 sm:divide-y-0 lg:divide-x ${
        period === "day" ? "lg:grid-cols-4" : "lg:grid-cols-5"
      }`}
    >
      {period === "day" ? (
        <>
          <div className="space-y-1 px-4 py-3">
            <div className="text-[11px] text-muted-foreground">区间累计总盈亏</div>
            <div className={`text-base font-bold tabular-nums ${pnlClass(dayStats.totStr)}`}>
              {formatSignedMaskedMoney(dayStats.totStr, privacyHidden)} {baseCurrency}
            </div>
            <div className="text-[11px] text-muted-foreground tabular-nums">
              日均 {formatSignedMaskedMoney(dayStats.avgStr, privacyHidden)} · 累计率{" "}
              {analytics?.cumulative_rate_pct ? `${formatSigned(analytics.cumulative_rate_pct)}%` : "--"}
            </div>
          </div>

          <div className="space-y-1 px-4 py-3">
            <div className="text-[11px] text-muted-foreground">交易日胜率</div>
            <div className="text-base font-bold text-foreground tabular-nums">{dayStats.winPct}%</div>
            <div className="text-[11px] text-muted-foreground tabular-nums">
              {dayStats.gains} 盈 / {dayStats.losses} 亏（共 {dayStats.activeDays} 日）
            </div>
          </div>

          <div className="space-y-1 px-4 py-3">
            <div className="text-[11px] text-muted-foreground">最好 / 最差单日</div>
            <div className={`text-base font-bold tabular-nums ${pnlClass(dayStats.best?.daily_pnl)}`}>
              {dayStats.best ? formatSignedMaskedMoney(dayStats.best.daily_pnl, privacyHidden) : "--"}
            </div>
            <div className="text-[11px] text-muted-foreground tabular-nums">
              {dayStats.best ? dayStats.best.date.slice(5) : "--"} · 最差{" "}
              {dayStats.worst
                ? `${formatSignedMaskedMoney(dayStats.worst.daily_pnl, privacyHidden)} (${dayStats.worst.date.slice(5)})`
                : "--"}
            </div>
          </div>

          <div className="space-y-1 px-4 py-3">
            <div className="text-[11px] text-muted-foreground">净值指数与最大回撤</div>
            <div className="text-base font-bold text-foreground tabular-nums">
              {formatGroupedDecimal(analytics?.net_value_index ?? "1000.00")}
            </div>
            <div className="text-[11px] text-muted-foreground tabular-nums">
              回撤 <strong className="text-pnl-down">-{analytics?.max_drawdown_pct ?? "0.00"}%</strong> ·{" "}
              盈亏比 {analytics?.profit_loss_ratio ? `${analytics.profit_loss_ratio}x` : "--"}
            </div>
          </div>
        </>
      ) : (
        <>
          <div className="space-y-1 px-4 py-3">
            <div className="text-[11px] text-muted-foreground">
              最新{dimName} ({latestBucket?.period ?? "--"})
            </div>
            <div className={`text-base font-bold tabular-nums ${pnlClass(latestBucket?.total_pnl)}`}>
              {latestBucket ? formatSignedMaskedMoney(latestBucket.total_pnl, privacyHidden) : "--"}{" "}
              {baseCurrency}
            </div>
            <div className="text-[11px] text-muted-foreground tabular-nums">
              {latestBucket ? `${latestBucket.trading_days} 个交易日` : "--"}
            </div>
          </div>

          <div className="space-y-1 px-4 py-3">
            <div className="text-[11px] text-muted-foreground">{dimName} A股/股票</div>
            <div className={`text-base font-bold tabular-nums ${pnlClass(latestBucket?.stock_pnl)}`}>
              {latestBucket ? formatSignedMaskedMoney(latestBucket.stock_pnl, privacyHidden) : "--"}
            </div>
            <div className="text-[11px] text-muted-foreground">T+0 实时结算贡献</div>
          </div>

          <div className="space-y-1 px-4 py-3">
            <div className="text-[11px] text-muted-foreground">{dimName} QDII/基金</div>
            <div className={`text-base font-bold tabular-nums ${pnlClass(latestBucket?.fund_pnl)}`}>
              {latestBucket ? formatSignedMaskedMoney(latestBucket.fund_pnl, privacyHidden) : "--"}
            </div>
            <div className="text-[11px] text-muted-foreground">含 T+1 官方净值归因</div>
          </div>

          <div className="space-y-1 px-4 py-3">
            <div className="text-[11px] text-muted-foreground">{dimName} 加密资产</div>
            <div
              className={`text-base font-bold tabular-nums ${pnlClass(latestBucket?.crypto_pnl)}`}
            >
              {latestBucket
                ? formatSignedMaskedMoney(latestBucket.crypto_pnl ?? "0.00", privacyHidden)
                : "--"}
            </div>
            <div className="text-[11px] text-muted-foreground">现货 + 合约 7×24 实时</div>
          </div>

          <div className="space-y-1 px-4 py-3">
            <div className="text-[11px] text-muted-foreground">{dimName}日胜率与盈亏</div>
            <div className="text-base font-bold text-foreground tabular-nums">
              {latestBucket?.win_rate_pct ? `${latestBucket.win_rate_pct}%` : "--"}
            </div>
            <div className="text-[11px] text-muted-foreground tabular-nums">
              {latestBucket
                ? `${latestBucket.win_days} 盈 / ${Math.max(0, latestBucket.trading_days - latestBucket.win_days)} 亏`
                : "--"}
            </div>
          </div>
        </>
      )}
    </div>
  );
}

// 周期汇总可排序明细表：表头触发升降序切换，悬停行透出 A股/QDII/加密完整盈亏贡献。
export function InvestmentPeriodSummaryTable({
  dimName,
  summaries,
  sortCol,
  onToggleSort,
  privacyHidden,
}: {
  dimName: string;
  summaries: PeriodSummaryItem[];
  sortCol: PeriodSortCol;
  onToggleSort: (col: PeriodSortCol) => void;
  privacyHidden: boolean;
}) {
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  if (summaries.length === 0) return null;

  return (
    <div className="overflow-x-auto rounded-[var(--radius)] border border-border">
      <table className="w-full min-w-[640px] border-collapse text-left text-xs">
        <thead>
          <tr className="border-b border-border bg-surface-subtle text-[11px] font-semibold text-muted-foreground">
            {(
              [
                { key: "period", label: `${dimName}统计周期`, right: false },
                { key: "trading_days", label: "交易天数", right: true },
                { key: "win_rate", label: "胜率", right: true },
                { key: "stock_pnl", label: "A股盈亏", right: true },
                { key: "fund_pnl", label: "QDII/基金盈亏", right: true },
                { key: "crypto_pnl", label: "加密资产盈亏", right: true },
                { key: "total_pnl", label: "周期总盈亏", right: true },
              ] as const
            ).map((col) => (
              <th key={col.key} className={`px-3.5 py-2 ${col.right ? "text-right" : ""}`}>
                <button
                  type="button"
                  onClick={() => onToggleSort(col.key)}
                  className={`inline-flex items-center gap-1 hover:text-foreground ${
                    sortCol === col.key ? "text-accent-ink" : ""
                  }`}
                >
                  <span>{col.label}</span>
                  <ArrowDownUp className="h-3 w-3 opacity-60" aria-hidden="true" />
                </button>
              </th>
            ))}
          </tr>
        </thead>
        <tbody className="divide-y divide-border" onMouseLeave={hideTooltip}>
          {summaries.map((s) => (
            <tr
              key={s.period}
              className="transition-colors hover:bg-surface-subtle/40"
              onMouseEnter={(e) =>
                showTooltip(
                  {
                    title: s.period,
                    subtitle: `共 ${s.trading_days} 个交易日`,
                    rows: [
                      {
                        label: "周期总盈亏",
                        value: formatSignedMaskedMoney(s.total_pnl, privacyHidden),
                        color: Number(s.total_pnl) >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
                        emphasis: true,
                      },
                      {
                        label: "A股/股票",
                        value: formatSignedMaskedMoney(s.stock_pnl, privacyHidden),
                        color: "var(--chart-1)",
                      },
                      {
                        label: "QDII/基金",
                        value: formatSignedMaskedMoney(s.fund_pnl, privacyHidden),
                        color: "var(--chart-2)",
                      },
                      {
                        label: "加密资产",
                        value: formatSignedMaskedMoney(s.crypto_pnl ?? "0.00", privacyHidden),
                        color: "var(--chart-6)",
                      },
                      { label: "日胜率", value: s.win_rate_pct ? `${s.win_rate_pct}%` : "--" },
                    ],
                  },
                  e.clientX,
                  e.clientY,
                )
              }
              onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
            >
              <td className="px-3.5 py-2 font-mono font-semibold text-foreground">{s.period}</td>
              <td className="px-3.5 py-2 text-right text-muted-foreground tabular-nums">
                {s.trading_days} 天 ({s.win_days}盈)
              </td>
              <td className="px-3.5 py-2 text-right text-foreground tabular-nums">
                {s.win_rate_pct ? `${s.win_rate_pct}%` : "--"}
              </td>
              <td className={`px-3.5 py-2 text-right tabular-nums ${pnlClass(s.stock_pnl)}`}>
                {formatSignedMaskedMoney(s.stock_pnl, privacyHidden)}
              </td>
              <td className={`px-3.5 py-2 text-right tabular-nums ${pnlClass(s.fund_pnl)}`}>
                {formatSignedMaskedMoney(s.fund_pnl, privacyHidden)}
              </td>
              <td className={`px-3.5 py-2 text-right tabular-nums ${pnlClass(s.crypto_pnl)}`}>
                {formatSignedMaskedMoney(s.crypto_pnl ?? "0.00", privacyHidden)}
              </td>
              <td className={`px-3.5 py-2 text-right font-bold tabular-nums ${pnlClass(s.total_pnl)}`}>
                {formatSignedMaskedMoney(s.total_pnl, privacyHidden)}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
