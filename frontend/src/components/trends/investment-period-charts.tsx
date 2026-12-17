"use client";

import { useMemo, useState } from "react";
import { pnlClass } from "@/components/investments/positions-table";
import {
  type CurveMetric,
  InvestmentSvgBars,
  InvestmentSvgCurve,
} from "@/components/trends/investment-svg-charts";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type {
  InvestmentPeriodAnalytics,
  PeriodSummaryItem,
  TrendPointOut,
} from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatSignedMaskedMoney } from "@/lib/format";

type PeriodGranularity = "day" | "week" | "month" | "year";

interface InvestmentPeriodChartsProps {
  points: TrendPointOut[];
  analytics?: InvestmentPeriodAnalytics;
  weeklySummaries: PeriodSummaryItem[];
  monthlySummaries: PeriodSummaryItem[];
  yearlySummaries: PeriodSummaryItem[];
  selectedDate: string | null;
  onSelectDate: (date: string) => void;
  baseCurrency: string;
  privacyHidden: boolean;
}

export function InvestmentPeriodCharts({
  points,
  analytics,
  weeklySummaries,
  monthlySummaries,
  yearlySummaries,
  selectedDate,
  onSelectDate,
  baseCurrency,
  privacyHidden,
}: InvestmentPeriodChartsProps) {
  const [period, setPeriod] = useState<PeriodGranularity>("day");
  const [metric, setMetric] = useState<CurveMetric>("cumulative_pnl");

  const curvePoints = useMemo(() => {
    if (metric === "net_worth") return points.filter((p) => p.has_full_net_worth);
    return points;
  }, [points, metric]);

  const barItems = useMemo(() => {
    if (period === "day") {
      return points.map((p) => ({
        key: p.date,
        label: p.date.slice(5),
        pnl: Number(p.daily_pnl),
        rawPnl: p.daily_pnl,
        clickable: true,
      }));
    }
    const list =
      period === "week"
        ? weeklySummaries
        : period === "month"
          ? monthlySummaries
          : yearlySummaries;
    return [...list].reverse().map((s) => ({
      key: s.period,
      label: s.period,
      pnl: Number(s.total_pnl),
      rawPnl: s.total_pnl,
      clickable: false,
    }));
  }, [period, points, weeklySummaries, monthlySummaries, yearlySummaries]);

  const activeSummaries =
    period === "week"
      ? weeklySummaries
      : period === "month"
        ? monthlySummaries
        : period === "year"
          ? yearlySummaries
          : [];

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <SegmentedControl
          ariaLabel="选择统计周期粒度"
          value={period}
          onChange={setPeriod}
          options={[
            { value: "day", label: "按日" },
            { value: "week", label: "按周" },
            { value: "month", label: "按月" },
            { value: "year", label: "按年" },
          ]}
        />
        <SegmentedControl
          ariaLabel="切换曲线口径"
          value={metric}
          onChange={setMetric}
          options={[
            { value: "cumulative_pnl", label: "累计收益 (元)" },
            { value: "net_value_index", label: "净值指数" },
            { value: "net_worth", label: "总净资产 (12-16起)" },
          ]}
        />
      </div>

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <div className="ol-metric-well p-4">
          <div className="mb-2 text-xs font-bold text-foreground">
            {metric === "cumulative_pnl"
              ? `累计投资收益曲线 (${baseCurrency})`
              : metric === "net_value_index"
                ? "组合净值指数走势 (基准 1,000.00)"
                : `全账户总净资产曲线 (${baseCurrency})`}
          </div>
          <InvestmentSvgCurve
            curvePoints={curvePoints}
            metric={metric}
            selectedDate={selectedDate}
            onSelectDate={onSelectDate}
            privacyHidden={privacyHidden}
          />
        </div>
        <div className="ol-metric-well p-4">
          <div className="mb-2 text-xs font-bold text-foreground">
            {period === "day"
              ? "每日盈亏分布柱状图"
              : period === "week"
                ? "每周投资盈亏柱状图"
                : period === "month"
                  ? "每月投资盈亏柱状图"
                  : "每年投资盈亏柱状图"}
          </div>
          <InvestmentSvgBars
            barItems={barItems}
            selectedDate={selectedDate}
            onSelectDate={onSelectDate}
            privacyHidden={privacyHidden}
          />
        </div>
      </div>

      {/* Period Analytics Strip */}
      <div className="grid grid-cols-2 gap-2.5 sm:grid-cols-4">
        <div className="ol-metric-well px-3.5 py-2.5">
          <div className="text-[11px] text-muted-foreground">区间累计盈亏 / 净值</div>
          <div
            className={`mt-0.5 text-sm font-bold tabular-nums ${pnlClass(analytics?.cumulative_pnl)}`}
          >
            {formatSignedMaskedMoney(analytics?.cumulative_pnl ?? "0.00", privacyHidden)}{" "}
            <span className="text-[11px] font-medium text-muted-foreground">
              (指数 {formatGroupedDecimal(analytics?.net_value_index ?? "1000.00")})
            </span>
          </div>
        </div>
        <div className="ol-metric-well px-3.5 py-2.5">
          <div className="text-[11px] text-muted-foreground">胜率 (盈 / 亏交易日)</div>
          <div className="mt-0.5 text-sm font-bold text-foreground tabular-nums">
            {analytics?.win_rate_pct ? `${analytics.win_rate_pct}%` : "--"}{" "}
            <span className="text-[11px] font-normal text-muted-foreground">
              ({analytics?.win_days ?? 0}盈 / {analytics?.loss_days ?? 0}亏)
            </span>
          </div>
        </div>
        <div className="ol-metric-well px-3.5 py-2.5">
          <div className="text-[11px] text-muted-foreground">最大回撤 / 盈亏比</div>
          <div className="mt-0.5 text-sm font-bold text-foreground tabular-nums">
            -{analytics?.max_drawdown_pct ?? "0.00"}% ·{" "}
            {analytics?.profit_loss_ratio ? `${analytics.profit_loss_ratio}x` : "--"}
          </div>
        </div>
        <div className="ol-metric-well px-3.5 py-2.5">
          <div className="text-[11px] text-muted-foreground">最佳 / 最差单日</div>
          <div className="mt-0.5 text-xs font-semibold tabular-nums">
            <span className="text-pnl-up">
              {analytics?.best_day_pnl
                ? formatSignedMaskedMoney(analytics.best_day_pnl, privacyHidden)
                : "--"}
            </span>
            <span className="mx-1 text-muted-foreground">/</span>
            <span className="text-pnl-down">
              {analytics?.worst_day_pnl
                ? formatSignedMaskedMoney(analytics.worst_day_pnl, privacyHidden)
                : "--"}
            </span>
          </div>
        </div>
      </div>

      {activeSummaries.length > 0 ? (
        <div className="overflow-x-auto rounded-[var(--radius)] border border-border">
          <table className="w-full min-w-[540px] border-collapse text-left text-xs">
            <thead>
              <tr className="border-b border-border bg-surface-subtle text-[11px] font-semibold text-muted-foreground">
                <th className="px-3.5 py-2">周期</th>
                <th className="px-3 py-2 text-right">交易日</th>
                <th className="px-3 py-2 text-right">胜率</th>
                <th className="px-3 py-2 text-right">A股/股票盈亏</th>
                <th className="px-3 py-2 text-right">QDII/基金盈亏</th>
                <th className="px-3.5 py-2 text-right">周期合计盈亏</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-border">
              {activeSummaries.map((s) => (
                <tr key={s.period} className="hover:bg-surface-subtle/40">
                  <td className="px-3.5 py-2 font-mono font-semibold text-foreground">{s.period}</td>
                  <td className="px-3 py-2 text-right text-muted-foreground tabular-nums">
                    {s.trading_days} 天
                  </td>
                  <td className="px-3 py-2 text-right text-foreground tabular-nums">
                    {s.win_rate_pct ? `${s.win_rate_pct}%` : "--"}
                  </td>
                  <td className={`px-3 py-2 text-right tabular-nums ${pnlClass(s.stock_pnl)}`}>
                    {formatSignedMaskedMoney(s.stock_pnl, privacyHidden)}
                  </td>
                  <td className={`px-3 py-2 text-right tabular-nums ${pnlClass(s.fund_pnl)}`}>
                    {formatSignedMaskedMoney(s.fund_pnl, privacyHidden)}
                  </td>
                  <td
                    className={`px-3.5 py-2 text-right font-bold tabular-nums ${pnlClass(s.total_pnl)}`}
                  >
                    {formatSignedMaskedMoney(s.total_pnl, privacyHidden)}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : null}
    </div>
  );
}
