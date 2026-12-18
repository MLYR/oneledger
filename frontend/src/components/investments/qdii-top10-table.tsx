"use client";

import { useState } from "react";
import { ChevronDown, ChevronUp, RefreshCw } from "lucide-react";
import {
  formatSigned,
  pnlClass,
  trimTrailingZeros,
} from "@/components/investments/positions-table";
import type { QdiiHoldingQuoteOut } from "@/lib/api/market";
import { formatGroupedDecimal } from "@/lib/format";

interface QdiiTop10TableProps {
  holdings: QdiiHoldingQuoteOut[];
  reportQuarter?: string | null;
  weightSum?: string | null;
  coveredCount: number;
  weightedChangePct?: string | null;
  estimatedEquityPct?: string | null;
  equityRatioLabel: string;
  refreshingQuotes: boolean;
  refreshingTop10: boolean;
  onRefreshQuotes: () => void;
  onRefreshTop10: () => void;
}

export function QdiiTop10Table({
  holdings,
  reportQuarter,
  weightSum,
  coveredCount,
  weightedChangePct,
  estimatedEquityPct,
  equityRatioLabel,
  refreshingQuotes,
  refreshingTop10,
  onRefreshQuotes,
  onRefreshTop10,
}: QdiiTop10TableProps) {
  const totalCount = holdings.length;
  const isBusy = refreshingQuotes || refreshingTop10;
  const isFullHoldings = totalCount > 10;
  const [expanded, setExpanded] = useState(false);
  const visibleHoldings = isFullHoldings && !expanded ? holdings.slice(0, 10) : holdings;

  return (
    <div
      className="border border-border bg-background p-3.5"
      style={{ borderRadius: "var(--radius)" }}
    >
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex flex-wrap items-center gap-1.5 text-xs">
          <span className="font-semibold text-foreground">
            {isFullHoldings ? `全量持仓穿透（共 ${totalCount} 支）` : "季报重仓股（Tier 2）"}
          </span>
          {reportQuarter ? (
            <span className="ol-badge tabular-nums">{reportQuarter}</span>
          ) : null}
          {totalCount > 0 ? (
            <span
              className={`ol-badge tabular-nums ${
                coveredCount === totalCount ? "ol-badge-ok" : "ol-badge-warn"
              }`}
            >
              覆盖 {coveredCount}/{totalCount}
            </span>
          ) : null}
        </div>

        <div className="flex flex-wrap items-center gap-1.5">
          {totalCount > 0 ? (
            <button
              type="button"
              disabled={isBusy}
              onClick={onRefreshQuotes}
              className="ol-tool-btn px-2.5 py-1 text-xs"
            >
              <RefreshCw
                className={`h-3 w-3 ${refreshingQuotes ? "animate-spin" : ""}`}
                aria-hidden="true"
              />
              <span>{refreshingQuotes ? "刷新中..." : "刷新报价"}</span>
            </button>
          ) : null}
          <button
            type="button"
            disabled={isBusy}
            onClick={onRefreshTop10}
            className="ol-tool-btn px-2.5 py-1 text-xs"
          >
            <RefreshCw
              className={`h-3 w-3 ${refreshingTop10 ? "animate-spin" : ""}`}
              aria-hidden="true"
            />
            <span>{refreshingTop10 ? "抓取中..." : "刷新持仓明细"}</span>
          </button>
        </div>
      </div>

      {totalCount > 0 ? (
        <>
          <div className="ol-metric-well mt-2.5 grid grid-cols-3 gap-2 px-3 py-2 text-[11px]">
            <div>
              <div className="text-muted-foreground">
                {isFullHoldings ? "持仓合计占比" : "前十合计占比"}
              </div>
              <div className="mt-0.5 font-semibold text-foreground tabular-nums">
                {weightSum ? `${weightSum}%` : "--"}
              </div>
            </div>
            <div>
              <div className="text-muted-foreground">重仓加权涨跌</div>
              <div className={`mt-0.5 font-semibold tabular-nums ${pnlClass(weightedChangePct)}`}>
                {weightedChangePct ? `${formatSigned(weightedChangePct)}%` : "--"}
              </div>
            </div>
            <div>
              <div className="text-muted-foreground">折算仓位 ({equityRatioLabel})</div>
              <div className={`mt-0.5 font-semibold tabular-nums ${pnlClass(estimatedEquityPct)}`}>
                {estimatedEquityPct ? `${formatSigned(estimatedEquityPct)}%` : "--"}
              </div>
            </div>
          </div>

          {/* Desktop 6-column table */}
          <div
            className="mt-2.5 hidden overflow-x-auto border border-border bg-surface sm:block"
            style={{ borderRadius: "var(--radius-sm)" }}
          >
            <table className="w-full border-collapse text-left text-[11.5px]">
              <thead>
                <tr className="border-b border-border bg-surface-subtle/60 text-[10.5px] font-medium text-muted-foreground">
                  <th className="px-2.5 py-1.5">成分股</th>
                  <th className="px-2 py-1.5 text-right">占比</th>
                  <th className="px-2 py-1.5 text-right">收盘 / 最新价</th>
                  <th className="px-2 py-1.5 text-right">昨收</th>
                  <th className="px-2 py-1.5 text-right">涨跌幅</th>
                  <th className="px-2.5 py-1.5 text-right">估算贡献</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-border">
                {visibleHoldings.map((h) => (
                  <tr key={`${h.market}:${h.symbol}`} className="align-middle">
                    <td className="px-2.5 py-1.5">
                      <div className="flex items-center gap-1.5">
                        <span className="font-semibold text-foreground tabular-nums">
                          {h.symbol}
                        </span>
                        {h.trade_date ? (
                          <span className="ol-badge px-1.5 py-0 text-[10px] tabular-nums">
                            {h.trade_date.slice(5)}
                          </span>
                        ) : null}
                        {h.stale ? (
                          <span className="ol-badge ol-badge-warn px-1.5 py-0 text-[10px]">
                            缓存
                          </span>
                        ) : null}
                      </div>
                      {h.name ? (
                        <div className="max-w-[165px] truncate text-[10.5px] text-muted-foreground">
                          {h.name}
                        </div>
                      ) : null}
                    </td>
                    <td className="px-2 py-1.5 text-right font-medium text-foreground tabular-nums">
                      {h.weight_pct ? `${h.weight_pct}%` : "--"}
                    </td>
                    <td className="px-2 py-1.5 text-right tabular-nums">
                      {h.latest_price ? (
                        <div>
                          <span className="font-semibold text-foreground">
                            {formatGroupedDecimal(trimTrailingZeros(h.latest_price, 2))}
                          </span>
                          {h.currency ? (
                            <span className="ml-1 text-[10px] text-muted-foreground">
                              {h.currency}
                            </span>
                          ) : null}
                        </div>
                      ) : (
                        <span className="text-muted-foreground">--</span>
                      )}
                    </td>
                    <td className="px-2 py-1.5 text-right text-muted-foreground tabular-nums">
                      {h.prev_close ? formatGroupedDecimal(trimTrailingZeros(h.prev_close, 2)) : "--"}
                    </td>
                    <td className="px-2 py-1.5 text-right tabular-nums">
                      {h.change_pct ? (
                        <span className={`font-semibold ${pnlClass(h.change_pct)}`}>
                          {formatSigned(h.change_pct)}%
                        </span>
                      ) : (
                        <span className="ol-badge">暂无报价</span>
                      )}
                    </td>
                    <td
                      className={`px-2.5 py-1.5 text-right font-semibold tabular-nums ${pnlClass(h.contribution_pct)}`}
                    >
                      {h.contribution_pct ? `${formatSigned(h.contribution_pct)}%` : "--"}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          {/* Mobile vertical compact cards (<640px) */}
          <div className="mt-2.5 space-y-2 sm:hidden">
            {visibleHoldings.map((h) => (
              <div
                key={`${h.market}:${h.symbol}`}
                className="border border-border bg-surface px-3 py-2 text-[11px]"
                style={{ borderRadius: "var(--radius-sm)" }}
              >
                <div className="flex items-center justify-between gap-2">
                  <div className="min-w-0 truncate">
                    <span className="font-semibold text-foreground tabular-nums">{h.symbol}</span>
                    {h.name ? (
                      <span className="ml-1.5 text-muted-foreground">{h.name}</span>
                    ) : null}
                  </div>
                  <span className="shrink-0 font-medium text-primary tabular-nums">
                    占比 {h.weight_pct ? `${h.weight_pct}%` : "--"}
                  </span>
                </div>
                <div className="mt-1 flex items-center justify-between gap-2 tabular-nums">
                  <div className="text-muted-foreground">
                    <span>
                      现价{" "}
                      <strong className="text-foreground">
                        {h.latest_price
                          ? formatGroupedDecimal(trimTrailingZeros(h.latest_price, 2))
                          : "--"}
                      </strong>
                      {h.currency ? ` ${h.currency}` : ""}
                    </span>
                    {h.prev_close ? (
                      <span className="ml-2">
                        昨收 {formatGroupedDecimal(trimTrailingZeros(h.prev_close, 2))}
                      </span>
                    ) : null}
                  </div>
                  <div className="shrink-0">
                    {h.change_pct ? (
                      <span className={`font-semibold ${pnlClass(h.change_pct)}`}>
                        {formatSigned(h.change_pct)}%
                      </span>
                    ) : (
                      <span className="text-muted-foreground">暂无报价</span>
                    )}
                    {h.contribution_pct ? (
                      <span className={`ml-1.5 ${pnlClass(h.contribution_pct)}`}>
                        ({formatSigned(h.contribution_pct)}%)
                      </span>
                    ) : null}
                  </div>
                </div>
              </div>
            ))}
          </div>

          {isFullHoldings ? (
            <button
              type="button"
              onClick={() => setExpanded((prev) => !prev)}
              className="mt-2.5 flex w-full items-center justify-center gap-1 border border-border bg-surface-subtle/40 py-1.5 text-xs font-medium text-muted-foreground transition-colors hover:border-primary/50 hover:text-foreground"
              style={{ borderRadius: "var(--radius-sm)" }}
            >
              {expanded ? (
                <>
                  <ChevronUp className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>收起（仅显示前 10 支）</span>
                </>
              ) : (
                <>
                  <ChevronDown className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>展开全部 {totalCount} 支持仓</span>
                </>
              )}
            </button>
          ) : null}
        </>
      ) : (
        <p className="mt-2 text-[11px] text-muted-foreground">
          暂无已缓存的持仓数据。系统每周日自动抓取，也可点击右上角「刷新持仓明细」立即刷新。
        </p>
      )}
    </div>
  );
}
