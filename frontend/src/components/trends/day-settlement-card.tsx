"use client";

import { useMemo, useState } from "react";
import { TrendingUp } from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { EmptyState } from "@/components/ui/empty-state";
import type { TrendPointOut } from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";

interface DaySettlementCardProps {
  selectedPoint: TrendPointOut;
  baseCurrency: string;
  symbolToPositionId: Record<string, string>;
  onOpenPositionDetail: (positionId: string) => void;
  privacyHidden: boolean;
}

export function DaySettlementCard({
  selectedPoint,
  baseCurrency,
  symbolToPositionId,
  onOpenPositionDetail,
  privacyHidden,
}: DaySettlementCardProps) {
  const [itemFilter, setItemFilter] = useState<"all" | "stock" | "fund">("all");
  const [showFullNote, setShowFullNote] = useState(false);

  const dayItems = useMemo(() => {
    const raw = selectedPoint.items ?? [];
    if (itemFilter === "all") return raw;
    return raw.filter((it) => it.category === itemFilter);
  }, [selectedPoint, itemFilter]);

  const maxItemAbs = useMemo(
    () => Math.max(...dayItems.map((i) => Math.abs(Number(i.pnl_base))), 1),
    [dayItems],
  );

  const stockNum = Number(selectedPoint.stock_pnl ?? 0);
  const fundNum = Number(selectedPoint.fund_pnl ?? 0);
  const tugMax = Math.max(Math.abs(stockNum), Math.abs(fundNum), 1);

  return (
    <section className="grid grid-cols-1 gap-4 lg:grid-cols-12">
      <div className="ol-surface-card flex flex-col justify-between gap-4 p-5 lg:col-span-6">
        <div>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <h2 className="text-[15.5px] font-bold text-foreground">
                {selectedPoint.date} 收益交割
              </h2>
              <span
                className={
                  selectedPoint.settlement_status === "pending_qdii"
                    ? "ol-badge ol-badge-warn"
                    : selectedPoint.settlement_status === "intraday"
                      ? "ol-badge ol-badge-accent"
                      : "ol-badge ol-badge-ok"
                }
              >
                {selectedPoint.settlement_status === "pending_qdii"
                  ? "QDII 净值待公布"
                  : selectedPoint.settlement_status === "intraday"
                    ? "盘中估算"
                    : "已完整结算"}
              </span>
            </div>
            {selectedPoint.net_value_index ? (
              <span className="font-mono text-xs text-muted-foreground tabular-nums">
                净值指数 {formatGroupedDecimal(selectedPoint.net_value_index)}
              </span>
            ) : null}
          </div>

          <div className="mt-3 flex flex-wrap items-baseline gap-3">
            <span
              className={`text-3xl font-bold tracking-[-0.025em] tabular-nums ${pnlClass(selectedPoint.daily_pnl)}`}
            >
              {formatSignedMaskedMoney(selectedPoint.daily_pnl, privacyHidden)}
            </span>
            {selectedPoint.daily_pnl_pct ? (
              <span
                className={`ol-badge font-semibold tabular-nums ${pnlClass(selectedPoint.daily_pnl_pct)}`}
              >
                {formatSigned(selectedPoint.daily_pnl_pct)}%
              </span>
            ) : null}
            <span className="text-xs text-muted-foreground tabular-nums">
              组合市值 {formatMaskedMoney(selectedPoint.invest_total, privacyHidden)} {baseCurrency}
            </span>
          </div>

          {selectedPoint.note ? (
            <div className="ol-metric-well mt-3 p-3 text-xs leading-relaxed text-secondary-foreground">
              <p className={showFullNote ? "" : "line-clamp-2"}>{selectedPoint.note}</p>
              {selectedPoint.note.length > 90 ? (
                <button
                  type="button"
                  onClick={() => setShowFullNote((v) => !v)}
                  className="mt-1 font-semibold text-accent-ink hover:underline"
                >
                  {showFullNote ? "收起明细" : "展开完整交割说明"}
                </button>
              ) : null}
            </div>
          ) : null}
        </div>

        <div className="space-y-2 border-t border-border pt-3 text-xs">
          <div className="flex items-center justify-between text-[11px] text-muted-foreground">
            <span className="font-semibold text-foreground">双品类盈亏归因</span>
            <span>左亏 / 右盈</span>
          </div>
          {[
            { label: "A 股 / 股票", val: stockNum, str: selectedPoint.stock_pnl ?? "0.00" },
            { label: "QDII / 基金", val: fundNum, str: selectedPoint.fund_pnl ?? "0.00" },
          ].map((row) => {
            const pct = Math.min(50, (Math.abs(row.val) / tugMax) * 48);
            return (
              <div key={row.label} className="grid grid-cols-[84px_1fr_88px] items-center gap-2">
                <span className="text-[11px] font-medium text-muted-foreground">{row.label}</span>
                <div className="relative h-2.5 rounded-full bg-surface-subtle">
                  <div className="absolute inset-y-0 left-1/2 w-px bg-border-strong" />
                  {row.val !== 0 ? (
                    <div
                      className="absolute inset-y-0 rounded-full"
                      style={{
                        left: row.val >= 0 ? "50%" : `${50 - pct}%`,
                        width: `${Math.max(2, pct)}%`,
                        backgroundColor: row.val >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
                      }}
                    />
                  ) : null}
                </div>
                <span className={`text-right font-semibold tabular-nums ${pnlClass(row.str)}`}>
                  {formatSignedMaskedMoney(row.str, privacyHidden)}
                </span>
              </div>
            );
          })}
        </div>
      </div>

      <div className="ol-surface-card p-5 lg:col-span-6">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="text-[15.5px] font-bold text-foreground">当日品种盈亏归因</h2>
            <p className="text-[11.5px] text-muted-foreground">点击持仓品种可直接穿透看详情</p>
          </div>
          <div className="ol-segmented">
            {(
              [
                { value: "all", label: "全部" },
                { value: "stock", label: "股票" },
                { value: "fund", label: "基金" },
              ] as const
            ).map((f) => (
              <button
                key={f.value}
                type="button"
                data-active={itemFilter === f.value ? "true" : "false"}
                onClick={() => setItemFilter(f.value)}
                className="ol-segmented-item"
              >
                {f.label}
              </button>
            ))}
          </div>
        </div>

        {dayItems.length === 0 ? (
          <div className="mt-4">
            <EmptyState
              icon={TrendingUp}
              title="当日暂无品种归因明细"
              description={
                selectedPoint.settlement_status === "pending_qdii"
                  ? "QDII 基金净值将于晚间公布并自动回补。"
                  : "选中日期暂无可拆分的持仓变动。"
              }
              compact
            />
          </div>
        ) : (
          <div className="mt-3 max-h-[290px] divide-y divide-border overflow-y-auto pr-1">
            {dayItems.map((it) => {
              const posId = symbolToPositionId[it.symbol.toUpperCase()];
              const vNum = Number(it.pnl_base);
              const wPct = Math.min(100, (Math.abs(vNum) / maxItemAbs) * 100);
              return (
                <button
                  key={`${it.symbol}-${it.name}`}
                  type="button"
                  disabled={!posId}
                  onClick={() => posId && onOpenPositionDetail(posId)}
                  className={`flex w-full items-center justify-between gap-3 py-2.5 text-left text-xs transition-colors ${
                    posId ? "cursor-pointer hover:bg-surface-subtle/50" : "cursor-default"
                  }`}
                >
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-1.5">
                      <span className="truncate font-semibold text-foreground">{it.name}</span>
                      <span className="font-mono text-[10.5px] text-muted-foreground">
                        {it.symbol}
                      </span>
                    </div>
                    <div className="mt-1.5 h-1.5 w-full overflow-hidden rounded-full bg-surface-subtle">
                      <div
                        className="h-full rounded-full"
                        style={{
                          width: `${Math.max(3, wPct)}%`,
                          backgroundColor: vNum >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
                        }}
                      />
                    </div>
                  </div>
                  <div className="shrink-0 text-right tabular-nums">
                    <div className={`font-bold ${pnlClass(it.pnl_base)}`}>
                      {formatSignedMaskedMoney(it.pnl_base, privacyHidden)}
                    </div>
                    <div className={`text-[10.5px] ${pnlClass(it.change_pct)}`}>
                      {it.change_pct ? `${formatSigned(it.change_pct)}%` : "--"}
                    </div>
                  </div>
                </button>
              );
            })}
          </div>
        )}
      </div>
    </section>
  );
}
