"use client";
// 单日各持仓盈亏双向瀑布图：支持按股/基/加密筛选、排序及 FLIP 重排，点击可穿透持仓详情。

import { useEffect, useMemo, useRef, useState } from "react";
import { ArrowDownUp, TrendingUp } from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type { DailyHoldingPnlItem } from "@/lib/api/dashboard";
import { compareDecimalStrings } from "@/lib/decimal";
import { formatSignedMaskedMoney } from "@/lib/format";
import { animateSvgBars, runFlipReorder } from "@/lib/motion";

interface DayHoldingWaterfallProps {
  items: DailyHoldingPnlItem[];
  settlementStatus: string;
  symbolToPositionId: Record<string, string>;
  onOpenPositionDetail: (positionId: string) => void;
  privacyHidden: boolean;
}

type FilterKey = "all" | "stock" | "fund" | "crypto";
type SortKey = "pnl" | "pct" | "symbol";

export function DayHoldingWaterfall({
  items,
  settlementStatus,
  symbolToPositionId,
  onOpenPositionDetail,
  privacyHidden,
}: DayHoldingWaterfallProps) {
  const [itemFilter, setItemFilter] = useState<FilterKey>("all");
  const [sortBy, setSortBy] = useState<SortKey>("pnl");
  const listRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const sortedItems = useMemo(() => {
    const filtered =
      itemFilter === "all" ? items : items.filter((it) => it.category === itemFilter);
    return [...filtered].sort((a, b) => {
      if (sortBy === "symbol") return a.symbol.localeCompare(b.symbol, "en");
      if (sortBy === "pct") {
        return compareDecimalStrings(b.change_pct ?? "0", a.change_pct ?? "0");
      }
      // 按盈亏绝对值降序突出最大波动源；差额小于半分为防精度平局退回十进制字符串比较。
      const absDiff = Math.abs(Number(b.pnl_base)) - Math.abs(Number(a.pnl_base));
      if (Math.abs(absDiff) > 0.005) return absDiff;
      return compareDecimalStrings(b.pnl_base, a.pnl_base);
    });
  }, [items, itemFilter, sortBy]);

  const maxAbs = useMemo(
    () => Math.max(...sortedItems.map((i) => Math.abs(Number(i.pnl_base))), 1),
    [sortedItems],
  );

  // 仅在新一日持仓列表载入时重播横条展开动效；筛选与排序由 GSAP Flip 接管位移动画。
  useEffect(() => {
    animateSvgBars(listRef.current, "[data-wf-bar]", "x");
  }, [items]);

  function handleFilterChange(next: FilterKey) {
    runFlipReorder(listRef.current, "[data-wf-row]", () => setItemFilter(next));
  }

  function handleSortCycle() {
    const order: SortKey[] = ["pnl", "pct", "symbol"];
    const next = order[(order.indexOf(sortBy) + 1) % order.length];
    runFlipReorder(listRef.current, "[data-wf-row]", () => setSortBy(next));
  }

  const sortLabel = sortBy === "pnl" ? "按盈亏额" : sortBy === "pct" ? "按涨跌幅" : "按代码";

  return (
    <div className="ol-surface-card flex flex-col justify-between p-5">
      <div>
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h2 className="text-[15.5px] font-bold text-foreground">各持仓当日盈亏</h2>
          <div className="flex flex-wrap items-center gap-1.5">
            <SegmentedControl
              ariaLabel="筛选当日归因品种类别"
              value={itemFilter}
              onChange={handleFilterChange}
              options={[
                { value: "all", label: "全部" },
                { value: "stock", label: "股票" },
                { value: "fund", label: "基金" },
                { value: "crypto", label: "加密" },
              ]}
            />
            <button
              type="button"
              onClick={handleSortCycle}
              aria-label="切换瀑布排序方式"
              className="ol-tool-btn h-7 px-2 text-[11px]"
            >
              <ArrowDownUp className="h-3 w-3" aria-hidden="true" />
              <span>{sortLabel}</span>
            </button>
          </div>
        </div>

        {sortedItems.length === 0 ? (
          <div className="mt-4">
            <EmptyState
              icon={TrendingUp}
              title="当日暂无品种归因明细"
              description={
                settlementStatus === "pending_qdii"
                  ? "QDII 基金净值将于晚间公布并自动回补。"
                  : "选中日期暂无可拆分的持仓变动。"
              }
              compact
            />
          </div>
        ) : (
          <div
            ref={listRef}
            className="mt-3 max-h-[300px] divide-y divide-border overflow-y-auto pr-1"
            onMouseLeave={hideTooltip}
          >
            {sortedItems.map((it) => {
              const posId = symbolToPositionId[it.symbol.toUpperCase()];
              const vNum = Number(it.pnl_base);
              // 单侧瀑布条宽钳制在 4%–48%：保留微幅变动可见性，同时为中轴零线留出余量。
              const halfPct = Math.min(48, Math.max(4, (Math.abs(vNum) / maxAbs) * 48));
              const isUp = vNum >= 0;
              const col = isUp ? "var(--pnl-up)" : "var(--pnl-down)";

              return (
                <button
                  key={`${it.symbol}-${it.name}`}
                  data-wf-row
                  data-flip-id={`${it.symbol}-${it.name}`}
                  type="button"
                  disabled={!posId}
                  onClick={() => posId && onOpenPositionDetail(posId)}
                  onMouseEnter={(e) =>
                    showTooltip(
                      {
                        title: it.name,
                        subtitle: `${it.symbol} · ${
                          it.category === "fund"
                            ? "QDII/基金"
                            : it.category === "crypto"
                              ? it.asset_class === "CRYPTO_FUTURES"
                                ? "加密合约"
                                : "加密现货"
                              : "股票"
                        }`,
                        badge:
                          it.category === "fund"
                            ? "基金"
                            : it.category === "crypto"
                              ? it.asset_class === "CRYPTO_FUTURES"
                                ? "合约"
                                : "现货"
                              : "股票",
                        rows: [
                          {
                            label: "当日盈亏",
                            value: formatSignedMaskedMoney(it.pnl_base, privacyHidden),
                            color: col,
                            emphasis: true,
                          },
                          {
                            label: "当日涨跌",
                            value: it.change_pct ? `${formatSigned(it.change_pct)}%` : "--",
                          },
                        ],
                        footer: posId ? "点击打开持仓穿透详情" : undefined,
                      },
                      e.clientX,
                      e.clientY,
                    )
                  }
                  onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                  className={`grid w-full grid-cols-[minmax(0,1fr)_110px_82px] items-center gap-2.5 py-2.5 text-left text-xs transition-colors ${
                    posId ? "cursor-pointer hover:bg-surface-subtle/50" : "cursor-default"
                  }`}
                >
                  <div className="min-w-0">
                    <div className="flex items-center gap-1.5">
                      <span className="truncate font-semibold text-foreground">{it.name}</span>
                      <span className="ol-badge px-1.5 py-0">
                        {it.category === "fund"
                          ? "基"
                          : it.category === "crypto"
                            ? it.asset_class === "CRYPTO_FUTURES"
                              ? "合"
                              : "币"
                            : "股"}
                      </span>
                    </div>
                    <div className="font-mono text-[11px] text-muted-foreground">{it.symbol}</div>
                  </div>

                  {/* 以中轴零点为基准的双向瀑布条 */}
                  <div className="relative h-2.5 rounded-full bg-surface-subtle">
                    <div className="absolute inset-y-0 left-1/2 w-px bg-border-strong" />
                    {vNum !== 0 ? (
                      <div
                        data-wf-bar
                        className="absolute inset-y-0 rounded-full"
                        style={{
                          left: isUp ? "50%" : `${50 - halfPct}%`,
                          width: `${halfPct}%`,
                          backgroundColor: col,
                          transformOrigin: isUp ? "left center" : "right center",
                        }}
                      />
                    ) : null}
                  </div>

                  <div className="shrink-0 text-right tabular-nums">
                    <div className={`font-bold ${pnlClass(it.pnl_base)}`}>
                      {formatSignedMaskedMoney(it.pnl_base, privacyHidden)}
                    </div>
                    <div className={`text-[11px] ${pnlClass(it.change_pct)}`}>
                      {it.change_pct ? `${formatSigned(it.change_pct)}%` : "--"}
                    </div>
                  </div>
                </button>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}
