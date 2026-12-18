"use client";

import type { PositionItemOut } from "@/lib/api/investments";
import {
  divRatioPct,
  formatScaledDecimal,
  parseDecimalScaled,
} from "@/lib/decimal";
import {
  formatMaskedMoney,
  formatSignedMaskedMoney,
  formatSignedString,
} from "@/lib/format";

export interface PositionsAggregate {
  count: number;
  costBasisBase: string;
  marketValueBase: string;
  weightPct: string;
  hasYesterday: boolean;
  yesterdayPnlBase: string | null;
  yesterdayChangePct: string | null;
  liveCount: number;
  pendingCount: number;
  closedCount: number;
  livePnlBase: string | null;
  liveChangePct: string | null;
  unrealizedPnlBase: string;
  unrealizedPnlPct: string | null;
  breakevenGainPct: string | null;
  profitCushionPct: string | null;
}

function toneClass(value?: string | null): string {
  if (!value) return "text-muted-foreground";
  const trimmed = value.trim();
  if (trimmed.startsWith("-")) return "text-pnl-down";
  if (/^0+(\.0+)?$/.test(trimmed)) return "text-muted-foreground";
  return "text-pnl-up";
}

export function computePositionsAggregate(
  rows: PositionItemOut[],
  totalPortfolioMv?: string | null,
): PositionsAggregate {
  let costSum = 0n;
  let mvSum = 0n;
  let weightFallbackSum = 0n;
  let unrealizedSum = 0n;

  let hasYesterday = false;
  let yPnlSum = 0n;
  let yDenom = 0n;

  let liveCount = 0;
  let pendingCount = 0;
  let closedCount = 0;
  let livePnlSum = 0n;
  let liveDenom = 0n;

  for (const r of rows) {
    const cost = parseDecimalScaled(r.cost_basis_base) ?? 0n;
    const mv = parseDecimalScaled(r.market_value_base) ?? 0n;
    const wt = parseDecimalScaled(r.weight_pct) ?? 0n;
    const unr = parseDecimalScaled(r.unrealized_pnl_base) ?? 0n;

    costSum += cost;
    mvSum += mv;
    weightFallbackSum += wt;
    unrealizedSum += unr;

    const liveMissing =
      r.live_status === "pending_nav" ||
      r.live_status === "closed" ||
      r.live_pnl_base === null ||
      r.live_pnl_base === undefined;
    const lPnl = liveMissing ? null : parseDecimalScaled(r.live_pnl_base);
    if (lPnl === null) {
      if (r.live_status === "closed") closedCount += 1;
      else pendingCount += 1;
    } else {
      liveCount += 1;
      livePnlSum += lPnl;
      const livePrevMv = mv - lPnl;
      if (livePrevMv > 0n) liveDenom += livePrevMv;
    }

    if (r.yesterday_pnl_base !== null && r.yesterday_pnl_base !== undefined) {
      const yPnl = parseDecimalScaled(r.yesterday_pnl_base);
      if (yPnl !== null) {
        hasYesterday = true;
        yPnlSum += yPnl;
        const prevYStart = mv - (lPnl ?? 0n) - yPnl;
        if (prevYStart > 0n) yDenom += prevYStart;
      }
    }
  }

  const portfolioMv = parseDecimalScaled(totalPortfolioMv);
  const weightPct =
    portfolioMv !== null && portfolioMv > 0n
      ? (divRatioPct(mvSum, portfolioMv) ?? "0.00")
      : formatScaledDecimal(weightFallbackSum, 2);

  return {
    count: rows.length,
    costBasisBase: formatScaledDecimal(costSum, 2),
    marketValueBase: formatScaledDecimal(mvSum, 2),
    weightPct,
    hasYesterday,
    yesterdayPnlBase: hasYesterday ? formatScaledDecimal(yPnlSum, 2) : null,
    yesterdayChangePct: hasYesterday && yDenom > 0n ? divRatioPct(yPnlSum, yDenom) : null,
    liveCount,
    pendingCount,
    closedCount,
    livePnlBase: liveCount > 0 ? formatScaledDecimal(livePnlSum, 2) : null,
    liveChangePct: liveCount > 0 && liveDenom > 0n ? divRatioPct(livePnlSum, liveDenom) : null,
    unrealizedPnlBase: formatScaledDecimal(unrealizedSum, 2),
    unrealizedPnlPct: divRatioPct(unrealizedSum, costSum),
    breakevenGainPct:
      unrealizedSum < 0n && mvSum > 0n ? divRatioPct(-unrealizedSum, mvSum) : null,
    profitCushionPct:
      unrealizedSum > 0n && mvSum > 0n ? divRatioPct(unrealizedSum, mvSum) : null,
  };
}

interface PositionGroupFooterRowProps {
  label: string;
  agg: PositionsAggregate;
  privacyHidden: boolean;
  fundEstimateExcluded?: boolean;
}

export function PositionGroupFooterRow({
  label,
  agg,
  privacyHidden,
  fundEstimateExcluded = false,
}: PositionGroupFooterRowProps) {
  return (
    <tfoot>
      <tr className="border-t border-border-strong bg-surface-subtle/60 align-middle text-xs">
        <td className="px-4 py-2.5">
          <div className="flex flex-wrap items-center gap-1.5">
            <span className="font-bold text-foreground">{label}</span>
            <span className="ol-badge text-[10px] tabular-nums">{agg.count} 项</span>
          </div>
        </td>

        <td className="px-2.5 py-2.5 text-right text-muted-foreground tabular-nums">--</td>

        <td className="px-2.5 py-2.5 text-right">
          <div className={`font-semibold tabular-nums ${toneClass(agg.yesterdayPnlBase)}`}>
            {agg.yesterdayPnlBase !== null
              ? formatSignedMaskedMoney(agg.yesterdayPnlBase, privacyHidden)
              : "--"}
          </div>
          <div className={`mt-0.5 text-[10.5px] tabular-nums ${toneClass(agg.yesterdayChangePct)}`}>
            {agg.yesterdayChangePct ? `${formatSignedString(agg.yesterdayChangePct)}%` : "--"}
          </div>
        </td>

        <td className="px-2.5 py-2.5 text-right">
          {agg.liveCount === 0 && agg.closedCount > 0 && agg.pendingCount === 0 ? (
            <span className="ol-badge">待开盘</span>
          ) : agg.liveCount === 0 && agg.pendingCount > 0 ? (
            <span className={`ol-badge ${fundEstimateExcluded ? "" : "ol-badge-warn"}`}>
              {fundEstimateExcluded ? "未计估值" : "T+1 待公布"}
            </span>
          ) : (
            <>
              <div className={`font-semibold tabular-nums ${toneClass(agg.livePnlBase)}`}>
                {agg.livePnlBase !== null
                  ? formatSignedMaskedMoney(agg.livePnlBase, privacyHidden)
                  : "--"}
              </div>
              <div className="mt-0.5 text-[10.5px] tabular-nums">
                <span className={toneClass(agg.liveChangePct)}>
                  {agg.liveChangePct ? `${formatSignedString(agg.liveChangePct)}%` : "--"}
                </span>
                {agg.pendingCount > 0 ? (
                  <span className="ml-1 text-muted-foreground">
                    ({agg.liveCount}/{agg.count})
                  </span>
                ) : null}
              </div>
            </>
          )}
        </td>

        <td className="px-2.5 py-2.5 text-right">
          <div className="font-semibold text-foreground tabular-nums">
            本 {formatMaskedMoney(agg.costBasisBase, privacyHidden)}
          </div>
          <div className="mt-0.5 text-[10.5px] whitespace-nowrap text-muted-foreground tabular-nums">
            共 {agg.count} 项
          </div>
        </td>

        <td className="px-2.5 py-2.5 text-right">
          <div className="font-bold text-foreground tabular-nums">
            {formatMaskedMoney(agg.marketValueBase, privacyHidden)}
          </div>
          <div className="mt-0.5 text-[10.5px] text-muted-foreground tabular-nums">
            占比 {agg.weightPct}%
          </div>
        </td>

        <td className="px-2.5 py-2.5 text-right">
          <div className={`font-bold tabular-nums ${toneClass(agg.unrealizedPnlBase)}`}>
            {formatSignedMaskedMoney(agg.unrealizedPnlBase, privacyHidden)}
          </div>
          <div className="mt-0.5 text-[10.5px] tabular-nums">
            <span className={toneClass(agg.unrealizedPnlPct)}>
              {agg.unrealizedPnlPct ? `${formatSignedString(agg.unrealizedPnlPct)}%` : "--"}
            </span>
            {agg.breakevenGainPct ? (
              <span className="ml-1 text-warning">回本+{agg.breakevenGainPct}%</span>
            ) : null}
          </div>
        </td>

        <td className="px-2.5 py-2.5 text-center text-muted-foreground">--</td>
        <td className="px-4 py-2.5 text-right" />
      </tr>
    </tfoot>
  );
}

interface PositionsGrandTotalCardProps {
  agg: PositionsAggregate;
  isFiltered: boolean;
  privacyHidden: boolean;
}

export function PositionsGrandTotalCard({
  agg,
  isFiltered,
  privacyHidden,
}: PositionsGrandTotalCardProps) {
  return (
    <section className="ol-surface-card p-4 sm:p-5">
      <div className="flex flex-wrap items-center justify-between gap-2 border-b border-border pb-3">
        <div className="flex items-center gap-2">
          <h3 className="text-xs font-bold tracking-wide text-foreground">
            {isFiltered ? "当前筛选合计" : "全部持仓合计"}
          </h3>
          <span className="text-[11px] text-muted-foreground">
            跨分组汇总口径（按当前列表实时累加）
          </span>
        </div>
        <span className="ol-badge tabular-nums">
          {agg.count} 项持仓 · 占总持仓 {agg.weightPct}%
        </span>
      </div>

      <div className="mt-3 grid grid-cols-2 gap-2.5 sm:grid-cols-3 lg:grid-cols-6">
        <div className="ol-metric-well px-3 py-2.5">
          <div className="text-[10.5px] text-muted-foreground">持仓总成本</div>
          <div className="mt-1 text-sm font-bold text-foreground tabular-nums">
            {formatMaskedMoney(agg.costBasisBase, privacyHidden)}
          </div>
          <div className="mt-0.5 text-[10.5px] text-muted-foreground tabular-nums">
            共 {agg.count} 项
          </div>
        </div>

        <div className="ol-metric-well px-3 py-2.5">
          <div className="text-[10.5px] text-muted-foreground">汇总市值 / 占比</div>
          <div className="mt-1 text-sm font-bold text-foreground tabular-nums">
            {formatMaskedMoney(agg.marketValueBase, privacyHidden)}
          </div>
          <div className="mt-0.5 text-[10.5px] text-muted-foreground tabular-nums">
            占组合 {agg.weightPct}%
          </div>
        </div>

        <div className="ol-metric-well px-3 py-2.5">
          <div className="text-[10.5px] text-muted-foreground">昨日已结算</div>
          <div className={`mt-1 text-sm font-bold tabular-nums ${toneClass(agg.yesterdayPnlBase)}`}>
            {agg.yesterdayPnlBase !== null
              ? formatSignedMaskedMoney(agg.yesterdayPnlBase, privacyHidden)
              : "--"}
          </div>
          <div className={`mt-0.5 text-[10.5px] tabular-nums ${toneClass(agg.yesterdayChangePct)}`}>
            {agg.yesterdayChangePct ? `${formatSignedString(agg.yesterdayChangePct)}%` : "--"}
          </div>
        </div>

        <div className="ol-metric-well px-3 py-2.5">
          <div className="text-[10.5px] text-muted-foreground">今日实时 / 估算</div>
          <div className={`mt-1 text-sm font-bold tabular-nums ${toneClass(agg.livePnlBase)}`}>
            {agg.livePnlBase !== null
              ? formatSignedMaskedMoney(agg.livePnlBase, privacyHidden)
              : "--"}
          </div>
          <div className="mt-0.5 text-[10.5px] tabular-nums">
            <span className={toneClass(agg.liveChangePct)}>
              {agg.liveChangePct ? `${formatSignedString(agg.liveChangePct)}%` : "--"}
            </span>
            {agg.pendingCount > 0 ? (
              <span className="ml-1 text-muted-foreground">
                ({agg.liveCount}/{agg.count} 实时)
              </span>
            ) : null}
          </div>
        </div>

        <div className="ol-metric-well px-3 py-2.5">
          <div className="text-[10.5px] text-muted-foreground">累计浮盈亏</div>
          <div className={`mt-1 text-sm font-bold tabular-nums ${toneClass(agg.unrealizedPnlBase)}`}>
            {formatSignedMaskedMoney(agg.unrealizedPnlBase, privacyHidden)}
          </div>
          <div className={`mt-0.5 text-[10.5px] tabular-nums ${toneClass(agg.unrealizedPnlPct)}`}>
            {agg.unrealizedPnlPct ? `${formatSignedString(agg.unrealizedPnlPct)}%` : "--"}
          </div>
        </div>

        <div className="ol-metric-well px-3 py-2.5">
          <div className="text-[10.5px] text-muted-foreground">
            {agg.breakevenGainPct ? "整体回本涨幅" : "盈利安全垫"}
          </div>
          {agg.breakevenGainPct ? (
            <>
              <div className="mt-1 text-sm font-bold text-warning tabular-nums">
                +{agg.breakevenGainPct}%
              </div>
              <div className="mt-0.5 text-[10.5px] text-muted-foreground">净亏补平所需涨幅</div>
            </>
          ) : (
            <>
              <div className={`mt-1 text-sm font-bold tabular-nums ${toneClass(agg.profitCushionPct)}`}>
                {agg.profitCushionPct ? `${agg.profitCushionPct}%` : "0.00%"}
              </div>
              <div className="mt-0.5 text-[10.5px] text-muted-foreground">净浮盈缓冲空间</div>
            </>
          )}
        </div>
      </div>
    </section>
  );
}
