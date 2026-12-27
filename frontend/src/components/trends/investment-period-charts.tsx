"use client";
// 投资走势与周期对比工作台：支持日/周/月/年粒度切换、三口径曲线对比与待公布过滤。

import { useMemo, useState } from "react";
import {
  InvestmentDailyBarChart,
  InvestmentGroupedPeriodBarChart,
} from "@/components/trends/investment-bar-chart";
import {
  InvestmentPeriodKpiStrip,
  InvestmentPeriodSummaryTable,
  type PeriodSortCol,
} from "@/components/trends/investment-period-summary";
import { type CurveMetric, InvestmentSvgCurve } from "@/components/trends/investment-svg-charts";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type {
  InvestmentPeriodAnalytics,
  PeriodSummaryItem,
  TrendPointOut,
} from "@/lib/api/dashboard";
import { formatSignedMaskedMoney } from "@/lib/format";
import { pnlClass } from "@/components/investments/positions-table";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";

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
  const [metric, setMetric] = useState<CurveMetric>("money");
  const [includePending, setIncludePending] = useState(true);
  const [sortCol, setSortCol] = useState<PeriodSortCol>("period");
  const [sortDesc, setSortDesc] = useState(true);

  const sourcePoints = useMemo(() => {
    // 关闭“含盘中/待公布”时仅保留 settled 日；净资产口径下额外排除无完整净资产的早期导入记录。
    const filtered = includePending
      ? points
      : points.filter((p) => p.settlement_status === "settled");
    if (metric === "net_worth") {
      return filtered.filter((p) => p.has_full_net_worth);
    }
    return filtered;
  }, [points, includePending, metric]);

  const activeSummaries = useMemo(
    () =>
      period === "week"
        ? weeklySummaries
        : period === "month"
          ? monthlySummaries
          : period === "year"
            ? yearlySummaries
            : [],
    [period, weeklySummaries, monthlySummaries, yearlySummaries],
  );

  const sortedSummaries = useMemo(() => {
    return [...activeSummaries].sort((a, b) => {
      let cmp = 0;
      if (sortCol === "period") cmp = a.period.localeCompare(b.period);
      else if (sortCol === "trading_days") cmp = a.trading_days - b.trading_days;
      else if (sortCol === "win_rate") {
        cmp = Number(a.win_rate_pct ?? 0) - Number(b.win_rate_pct ?? 0);
      } else {
        cmp = Number(a[sortCol]) - Number(b[sortCol]);
      }
      return sortDesc ? -cmp : cmp;
    });
  }, [activeSummaries, sortCol, sortDesc]);

  const dayStats = useMemo(() => {
    // 剔除 non_trading 休市日再累计收益与胜率，防止休市零值日稀释交易日胜率。
    let tot = 0n;
    let gains = 0;
    let activeDays = 0;
    let best: TrendPointOut | null = null;
    let worst: TrendPointOut | null = null;
    for (const p of sourcePoints) {
      if (p.settlement_status === "non_trading") continue;
      const val = parseDecimalScaled(p.daily_pnl) ?? 0n;
      tot += val;
      activeDays += 1;
      if (val > 0n) gains += 1;
      if (!best || val > (parseDecimalScaled(best.daily_pnl) ?? 0n)) best = p;
      if (!worst || val < (parseDecimalScaled(worst.daily_pnl) ?? 0n)) worst = p;
    }
    const avg = activeDays > 0 ? tot / BigInt(activeDays) : 0n;
    const winPct = activeDays > 0 ? ((gains / activeDays) * 100).toFixed(1) : "0.0";
    return {
      totStr: formatScaledDecimal(tot, 2),
      avgStr: formatScaledDecimal(avg, 2),
      gains,
      losses: Math.max(0, activeDays - gains),
      activeDays,
      winPct,
      best,
      worst,
    };
  }, [sourcePoints]);

  function toggleSort(col: PeriodSortCol) {
    if (sortCol === col) setSortDesc((v) => !v);
    else {
      setSortCol(col);
      setSortDesc(true);
    }
  }

  const dimName =
    period === "day" ? "按日" : period === "week" ? "按周" : period === "month" ? "按月" : "按年";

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
        <div className="flex flex-wrap items-center gap-2">
          <SegmentedControl
            ariaLabel="切换曲线口径"
            value={metric}
            onChange={setMetric}
            options={[
              { value: "money", label: "金额 (元)" },
              { value: "rate", label: "收益率 (%)" },
              { value: "net_worth", label: "总净资产" },
            ]}
          />
          <button
            type="button"
            onClick={() => setIncludePending((v) => !v)}
            className={`rounded-[var(--radius-sm)] border px-2.5 py-1.5 text-xs font-medium transition-colors ${
              includePending
                ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                : "border-border bg-surface-subtle text-muted-foreground hover:text-foreground"
            }`}
          >
            {includePending ? "含盘中/待公布" : "仅已完整结算"}
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-[1.15fr_1fr]">
        <div className="ol-metric-well flex min-w-0 flex-col gap-3 p-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h3 className="text-xs font-bold text-foreground">
              {metric === "money"
                ? `累计收益走势曲线 (${baseCurrency})`
                : metric === "rate"
                  ? "组合累计收益率曲线 (%)"
                  : `全账户总净资产曲线 (${baseCurrency})`}
            </h3>
            <div className="flex flex-wrap items-center gap-3 text-[11px] text-muted-foreground">
              {metric === "money" ? (
                <>
                  <span className="inline-flex items-center gap-1.5">
                    <span className="inline-block h-[3px] w-3.5 rounded-full bg-pnl-up" />
                    总累计
                  </span>
                  <span className="inline-flex items-center gap-1.5">
                    <span
                      className="inline-block h-[3px] w-3.5 rounded-full"
                      style={{ backgroundColor: "var(--chart-1)" }}
                    />
                    A股累计
                  </span>
                  <span className="inline-flex items-center gap-1.5">
                    <span
                      className="inline-block h-[3px] w-3.5 rounded-full"
                      style={{ backgroundColor: "var(--chart-2)" }}
                    />
                    QDII累计
                  </span>
                  <span className="inline-flex items-center gap-1.5">
                    <span
                      className="inline-block h-[3px] w-3.5 rounded-full"
                      style={{ backgroundColor: "var(--chart-6)" }}
                    />
                    加密累计
                  </span>
                </>
              ) : (
                <span className="inline-flex items-center gap-1.5">
                  <span className="inline-block h-[3px] w-3.5 rounded-full bg-primary" />
                  {metric === "rate" ? "本组合累计收益" : "总净资产"}
                </span>
              )}
            </div>
          </div>

          <InvestmentSvgCurve
            curvePoints={sourcePoints}
            metric={metric}
            selectedDate={selectedDate}
            onSelectDate={onSelectDate}
            privacyHidden={privacyHidden}
          />
        </div>

        <div className="ol-metric-well flex min-w-0 flex-col gap-3 p-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h3 className="text-xs font-bold text-foreground">
              {period === "day"
                ? metric === "rate"
                  ? "单日收益率分布 (%)"
                  : "单日净盈亏分布 (点击切换交割日)"
                : `${dimName}收益汇总对比 (${baseCurrency})`}
            </h3>
            <div className="flex flex-wrap items-center gap-3 text-[11px] text-muted-foreground">
              {period === "day" ? (
                <>
                  <span className="inline-flex items-center gap-1.5">
                    <span className="inline-block h-2.5 w-2.5 rounded-[3px] bg-pnl-up" />
                    当日盈利
                  </span>
                  <span className="inline-flex items-center gap-1.5">
                    <span className="inline-block h-2.5 w-2.5 rounded-[3px] bg-pnl-down" />
                    当日亏损
                  </span>
                </>
              ) : (
                <>
                  <span className="inline-flex items-center gap-1.5">
                    <span className="inline-block h-2.5 w-2.5 rounded-[3px] bg-foreground" />
                    总盈亏
                  </span>
                  <span className="inline-flex items-center gap-1.5">
                    <span
                      className="inline-block h-2.5 w-2.5 rounded-[3px]"
                      style={{ backgroundColor: "var(--chart-1)" }}
                    />
                    A股
                  </span>
                  <span className="inline-flex items-center gap-1.5">
                    <span
                      className="inline-block h-2.5 w-2.5 rounded-[3px]"
                      style={{ backgroundColor: "var(--chart-2)" }}
                    />
                    QDII
                  </span>
                  <span className="inline-flex items-center gap-1.5">
                    <span
                      className="inline-block h-2.5 w-2.5 rounded-[3px]"
                      style={{ backgroundColor: "var(--chart-6)" }}
                    />
                    加密资产
                  </span>
                </>
              )}
            </div>
          </div>

          {period === "day" ? (
            <InvestmentDailyBarChart
              points={sourcePoints}
              isRate={metric === "rate"}
              selectedDate={selectedDate}
              onSelectDate={onSelectDate}
              privacyHidden={privacyHidden}
            />
          ) : (
            <InvestmentGroupedPeriodBarChart
              summaries={activeSummaries}
              privacyHidden={privacyHidden}
            />
          )}
        </div>
      </div>

      {period === "day" ? (
        <div className="ol-metric-well flex flex-wrap items-center justify-between gap-3 px-4 py-2.5 text-xs tabular-nums">
          <div className="flex flex-wrap items-center gap-4 text-muted-foreground">
            <span>
              日均盈亏{" "}
              <strong className={pnlClass(dayStats.avgStr)}>
                {formatSignedMaskedMoney(dayStats.avgStr, privacyHidden)} {baseCurrency}
              </strong>
            </span>
            <span>
              盈亏比{" "}
              <strong className="text-foreground">
                {analytics?.profit_loss_ratio ? `${analytics.profit_loss_ratio}x` : "--"}
              </strong>
            </span>
          </div>
          <div className="flex flex-wrap items-center gap-4 text-muted-foreground">
            <span>
              最好单日{" "}
              <strong className={pnlClass(dayStats.best?.daily_pnl)}>
                {dayStats.best
                  ? `${formatSignedMaskedMoney(dayStats.best.daily_pnl, privacyHidden)} (${dayStats.best.date.slice(5)})`
                  : "--"}
              </strong>
            </span>
            <span>
              最差单日{" "}
              <strong className={pnlClass(dayStats.worst?.daily_pnl)}>
                {dayStats.worst
                  ? `${formatSignedMaskedMoney(dayStats.worst.daily_pnl, privacyHidden)} (${dayStats.worst.date.slice(5)})`
                  : "--"}
              </strong>
            </span>
          </div>
        </div>
      ) : (
        <>
          <InvestmentPeriodKpiStrip
            period={period}
            dimName={dimName}
            dayStats={dayStats}
            analytics={analytics}
            latestBucket={activeSummaries[0] ?? null}
            baseCurrency={baseCurrency}
            privacyHidden={privacyHidden}
          />
          <InvestmentPeriodSummaryTable
            dimName={dimName}
            summaries={sortedSummaries}
            sortCol={sortCol}
            onToggleSort={toggleSort}
            privacyHidden={privacyHidden}
          />
        </>
      )}
    </div>
  );
}
