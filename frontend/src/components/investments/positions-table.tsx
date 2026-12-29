"use client";
// 持仓分组明细表：支持市场/账户分组、QDII 盘中估值开关、纯字符串舍入工具及单行悬浮操作菜单。

import { useEffect, useMemo, useRef, useState } from "react";
import { Briefcase } from "lucide-react";
import { PositionRowActions } from "@/components/investments/position-row-actions";
import type { PositionSortKey } from "@/components/investments/positions-filter-bar";
import { PositionsTableColGroup, PositionsTableHead, resolveFirstColLabel } from "@/components/investments/positions-table-head";
import { PositionGroupFooterRow, PositionsGrandTotalCard, computePositionsAggregate } from "@/components/investments/positions-totals";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { EmptyState } from "@/components/ui/empty-state";
import { MiniSparkline } from "@/components/ui/mini-sparkline";
import type { PositionItemOut } from "@/lib/api/investments";
import type { AssetClass } from "@/lib/api/market";
import { formatGroupedDecimal, formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";
import { isEstimatedFundItem } from "@/lib/positions-valuation";

export type GroupByMode = "market" | "account";

interface PositionsTableProps {
  items: PositionItemOut[];
  groupBy: GroupByMode;
  sortKey: PositionSortKey;
  sortDesc: boolean;
  totalPortfolioMv?: string | null;
  isFiltered?: boolean;
  includeFundEstimate?: boolean;
  hasEstimatedFunds?: boolean;
  excludedEstimatePnlById?: Record<string, string>;
  privacyHidden: boolean;
  onSortChange: (key: PositionSortKey) => void;
  onToggleFundEstimate?: () => void;
  onSelectPosition: (item: PositionItemOut) => void;
  onQuickTrade: (item: PositionItemOut) => void;
  onConfigureQdii: (item: PositionItemOut) => void;
  onMoveAccount: (item: PositionItemOut) => void;
  onInspectHistory: (item: PositionItemOut) => void;
  onDeletePosition: (item: PositionItemOut) => void;
}

const MARKET_LABELS: Record<AssetClass, string> = {
  CN_STOCK: "A 股 / 场内 ETF",
  HK_STOCK: "港股",
  US_STOCK: "美股",
  CN_FUND: "公募基金",
  CN_QDII: "QDII 基金",
  CRYPTO: "加密货币",
};

export function pnlClass(value?: string | null): string {
  if (!value) return "text-muted-foreground";
  const trimmed = value.trim();
  if (trimmed.startsWith("-")) return "text-pnl-down";
  if (/^0+(\.0+)?$/.test(trimmed)) return "text-muted-foreground";
  return "text-pnl-up";
}

export function formatSigned(value: string): string {
  const trimmed = value.trim();
  if (!trimmed || trimmed.startsWith("-") || /^0+(\.0+)?$/.test(trimmed)) return trimmed;
  return `+${trimmed}`;
}

export function trimTrailingZeros(value: string, minDecimals = 2, maxDecimals?: number): string {
  if (!value.includes(".")) return value;
  const [intPart, rawFrac] = value.split(".");
  let fracPart = rawFrac;
  if (maxDecimals !== undefined && fracPart.length > maxDecimals) {
    // 基于 BigInt 做纯字符串半入五舍，规避 JS Number 浮点精度误差
    const keep = fracPart.slice(0, maxDecimals);
    const roundUp = Number(fracPart[maxDecimals]) >= 5;
    if (roundUp) {
      const sign = intPart.startsWith("-") ? "-" : "";
      const absInt = intPart.replace(/^[+-]/, "");
      const scaled = BigInt(`${absInt}${keep}`) + 1n;
      const padded = scaled.toString().padStart(maxDecimals + 1, "0");
      const newInt = `${sign}${padded.slice(0, padded.length - maxDecimals)}`;
      let trimmed = padded.slice(padded.length - maxDecimals).replace(/0+$/, "");
      if (trimmed.length < minDecimals) trimmed = trimmed.padEnd(minDecimals, "0");
      return trimmed.length > 0 ? `${newInt}.${trimmed}` : newInt;
    }
    fracPart = keep;
  }
  let trimmed = fracPart.replace(/0+$/, "");
  if (trimmed.length < minDecimals) {
    trimmed = trimmed.padEnd(minDecimals, "0");
  }
  return trimmed.length > 0 ? `${intPart}.${trimmed}` : intPart;
}

export function maskAmount(value: string, hidden: boolean): string {
  return formatMaskedMoney(value, hidden);
}

export function PositionsTable({
  items,
  groupBy,
  sortKey,
  sortDesc,
  totalPortfolioMv,
  isFiltered = false,
  includeFundEstimate = true,
  hasEstimatedFunds = false,
  excludedEstimatePnlById,
  privacyHidden,
  onSortChange,
  onToggleFundEstimate,
  onSelectPosition,
  onQuickTrade,
  onConfigureQdii,
  onMoveAccount,
  onInspectHistory,
  onDeletePosition,
}: PositionsTableProps) {
  const [openMenuId, setOpenMenuId] = useState<string | null>(null);
  const menuContainerRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (!openMenuId) return;
    const onPointerDown = (e: MouseEvent) => {
      if (menuContainerRef.current && !menuContainerRef.current.contains(e.target as Node)) {
        setOpenMenuId(null);
      }
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") setOpenMenuId(null);
    };
    document.addEventListener("mousedown", onPointerDown);
    window.addEventListener("keydown", onKeyDown);
    return () => {
      document.removeEventListener("mousedown", onPointerDown);
      window.removeEventListener("keydown", onKeyDown);
    };
  }, [openMenuId]);

  const groups = useMemo(() => {
    const map = new Map<string, { title: string; rows: PositionItemOut[] }>();
    for (const item of items) {
      const key = groupBy === "market" ? item.asset_class : item.account_id;
      const title =
        groupBy === "market"
          ? (MARKET_LABELS[item.asset_class] ?? item.asset_class)
          : item.account_name;
      const existing = map.get(key);
      if (existing) {
        existing.rows.push(item);
      } else {
        map.set(key, { title, rows: [item] });
      }
    }
    return Array.from(map.entries());
  }, [items, groupBy]);

  const grandAgg = useMemo(
    () => computePositionsAggregate(items, totalPortfolioMv),
    [items, totalPortfolioMv],
  );

  if (items.length === 0) {
    return (
      <div className="ol-surface-card p-5">
        <EmptyState
          icon={Briefcase}
          title="没有符合条件的持仓"
          description="尝试调整筛选条件，或点击右上角「录入持仓」新增持仓记录。"
        />
      </div>
    );
  }

  return (
    <div className="space-y-4">
      {groups.map(([groupKey, group]) => {
        const groupAgg = computePositionsAggregate(group.rows, totalPortfolioMv);
        const footerLabel =
          groups.length === 1 ? (isFiltered ? "筛选合计" : "合计") : "分组小计";
        const groupHasExcluded = group.rows.some((r) =>
          Boolean(excludedEstimatePnlById?.[r.position_id]),
        );
        const showFundToggle =
          Boolean(onToggleFundEstimate) &&
          hasEstimatedFunds &&
          (groupKey === "CN_QDII" ||
            groupKey === "CN_FUND" ||
            (groupBy === "account" &&
              (groupHasExcluded || group.rows.some(isEstimatedFundItem))));
        return (
          <section key={groupKey} className="ol-surface-card">
            <div className="flex flex-wrap items-center justify-between gap-2 rounded-t-[var(--radius-lg)] border-b border-border bg-surface-subtle/70 px-4 py-3">
              <div className="flex items-center gap-2">
                <h2 className="text-[13px] font-bold tracking-wide text-foreground">{group.title}</h2>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                {showFundToggle && onToggleFundEstimate ? (
                  <div
                    role="group"
                    aria-label="切换是否包含基金今日盘中估值"
                    className="ol-segmented"
                  >
                    <button
                      type="button"
                      data-active={includeFundEstimate ? "true" : "false"}
                      onClick={() => { if (!includeFundEstimate) onToggleFundEstimate(); }}
                      className="ol-segmented-item"
                    >
                      含今日估值
                    </button>
                    <button
                      type="button"
                      data-active={!includeFundEstimate ? "true" : "false"}
                      onClick={() => { if (includeFundEstimate) onToggleFundEstimate(); }}
                      className="ol-segmented-item"
                    >
                      仅官方净值
                    </button>
                  </div>
                ) : null}
                <span className="ol-badge tabular-nums">{group.rows.length} 项持仓</span>
              </div>
            </div>

            <div className="overflow-x-auto">
              <table className="w-full min-w-[1120px] table-fixed border-collapse text-left text-xs">
                <PositionsTableColGroup />
                <PositionsTableHead
                  firstColLabel={resolveFirstColLabel(groupBy, groupKey)}
                  sortKey={sortKey}
                  sortDesc={sortDesc}
                  onSortChange={onSortChange}
                />
              <tbody className="divide-y divide-border">
                {group.rows.map((row, rowIdx) => {
                  const openUpwards = group.rows.length >= 2 && rowIdx >= group.rows.length - 1;
                  const isPendingNav = row.live_status === "pending_nav";
                  const isClosedWait =
                    row.live_status === "closed" &&
                    (row.live_pnl_base === null || row.live_pnl_base === undefined);
                  const isFundClass = row.asset_class === "CN_QDII" || row.asset_class === "CN_FUND";
                  const excludedEstPnl = excludedEstimatePnlById?.[row.position_id];
                  // 基金在盘中估值态不重复贴历史净值日期徽标，避免与「估」徽标语义混淆
                  const dateLabel =
                    row.price_date && !(isFundClass && row.is_estimated)
                      ? `${String(row.price_date).slice(5)}${
                          isFundClass
                            ? " 净值"
                            : row.live_status === "live"
                              ? " 盘中"
                              : " 收盘"
                        }`
                      : null;

                  return (
                    <tr
                      key={row.position_id}
                      onClick={() => onSelectPosition(row)}
                      className="cursor-pointer align-middle transition-colors hover:bg-surface-subtle/50"
                    >
                      <td className="px-4 py-3">
                        <div className="min-w-0">
                          <div className="flex items-center gap-1.5">
                            <button
                              type="button"
                              title={row.name}
                              onClick={(e) => { e.stopPropagation(); onSelectPosition(row); }}
                              className="min-w-0 flex-1 truncate text-left text-[13px] font-semibold text-foreground hover:text-accent-ink hover:underline"
                            >
                              {row.name}
                            </button>
                            {(row.round_count ?? 1) > 1 ? (
                              <span className="ol-badge shrink-0 tabular-nums">
                                第{row.round_count}轮
                              </span>
                            ) : null}
                            {dateLabel ? (
                              <span className="ol-badge shrink-0">{dateLabel}</span>
                            ) : null}
                          </div>
                          <div className="mt-0.5 flex items-center gap-1.5 truncate text-[11px] text-muted-foreground">
                            <span className="font-mono tabular-nums">{row.symbol}</span>
                            <span>·</span>
                            <span className="truncate">
                              {groupBy === "market" ? row.account_name : MARKET_LABELS[row.asset_class]}
                            </span>
                            <span>·</span>
                            <span className="shrink-0">{row.currency}</span>
                          </div>
                        </div>
                      </td>

                      <td className="px-2.5 py-3 text-right">
                        <div className="inline-flex items-center justify-end gap-1">
                          <span className="font-medium text-foreground tabular-nums">
                            {formatGroupedDecimal(trimTrailingZeros(row.latest_price, 2))}
                          </span>
                          <QdiiEstimateBadge
                            isEstimated={row.is_estimated}
                            valuationTier={row.valuation_tier}
                            valuationDetail={row.valuation_detail}
                            navDate={row.nav_date}
                            stale={row.stale}
                            asOf={row.as_of}
                            onConfigureClick={row.asset_class === "CN_QDII" ? () => onConfigureQdii(row) : undefined}
                          />
                        </div>
                        <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">{row.currency}</div>
                      </td>

                      {/* 最新已结算盈亏 */}
                      <td className="px-2.5 py-3 text-right">
                        <div className={`font-semibold tabular-nums ${pnlClass(row.yesterday_pnl_base)}`}>
                          {row.yesterday_pnl_base !== null && row.yesterday_pnl_base !== undefined
                            ? formatSignedMaskedMoney(row.yesterday_pnl_base, privacyHidden)
                            : "--"}
                        </div>
                        <div className={`mt-0.5 text-[11px] tabular-nums ${pnlClass(row.yesterday_change_pct)}`}>
                          {row.yesterday_change_pct ? `${formatSigned(row.yesterday_change_pct)}%` : "--"}
                        </div>
                      </td>

                      {/* 今日实时 / 盘中估值 / 待公布状态 */}
                      <td className="px-2.5 py-3 text-right">
                        {excludedEstPnl !== undefined ? (
                          <div>
                            <span className="ol-badge">未计估值</span>
                            <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                              估 {formatSignedMaskedMoney(excludedEstPnl, privacyHidden)}
                            </div>
                          </div>
                        ) : isPendingNav ? (
                          <span className="ol-badge ol-badge-warn">T+1 待公布</span>
                        ) : isClosedWait ? (
                          <span className="ol-badge">待开盘</span>
                        ) : (
                          <>
                            <div className={`font-semibold tabular-nums ${pnlClass(row.live_pnl_base)}`}>
                              {row.live_pnl_base !== null && row.live_pnl_base !== undefined
                                ? formatSignedMaskedMoney(row.live_pnl_base, privacyHidden)
                                : "--"}
                            </div>
                            <div className={`mt-0.5 text-[11px] tabular-nums ${pnlClass(row.live_change_pct)}`}>
                              {row.live_change_pct ? `${formatSigned(row.live_change_pct)}%` : "--"}
                            </div>
                          </>
                        )}
                      </td>

                      {/* 持有数量 / 均价与持仓成本 */}
                      <td className="px-2.5 py-3 text-right">
                        <div className="font-medium text-foreground tabular-nums">
                          {formatMaskedMoney(trimTrailingZeros(row.quantity, 0), privacyHidden)}
                        </div>
                        <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                          均 {formatGroupedDecimal(trimTrailingZeros(row.avg_cost, 2, 4))} · 本{" "}
                          {formatMaskedMoney(row.cost_basis_base, privacyHidden)}
                        </div>
                      </td>

                      {/* 持仓市值与组合占比 */}
                      <td className="px-2.5 py-3 text-right">
                        <div className="font-semibold text-foreground tabular-nums">
                          {formatMaskedMoney(row.market_value_base, privacyHidden)}
                        </div>
                        <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                          占比 {row.weight_pct ?? "0.00"}%
                        </div>
                      </td>

                      {/* 累计浮盈亏与回本涨幅提示 */}
                      <td className="px-2.5 py-3 text-right">
                        <div className={`font-semibold tabular-nums ${pnlClass(row.unrealized_pnl_base)}`}>
                          {formatSignedMaskedMoney(row.unrealized_pnl_base, privacyHidden)}
                        </div>
                        <div className="mt-0.5 text-[11px] tabular-nums">
                          <span className={pnlClass(row.unrealized_pnl_pct)}>
                            {row.unrealized_pnl_pct ? `${formatSigned(row.unrealized_pnl_pct)}%` : "--"}
                          </span>
                          {row.breakeven_gain_pct ? (
                            <span
                              className="ml-1 text-warning"
                              title={`当前浮亏，需上涨 ${row.breakeven_gain_pct}% 回到成本线`}
                            >
                              需涨{row.breakeven_gain_pct}%
                            </span>
                          ) : null}
                        </div>
                      </td>

                      {/* 近 14 日迷你走势线 */}
                      <td className="px-2 py-3 text-center">
                        <div className="inline-flex justify-center"><MiniSparkline values={row.sparkline ?? []} /></div>
                      </td>

                      {/* 行尾快捷操作菜单（阻止冒泡以免打开详情抽屉） */}
                      <td className="px-3 py-3 text-right" onClick={(e) => e.stopPropagation()}>
                        <PositionRowActions
                          row={row}
                          isOpen={openMenuId === row.position_id}
                          openUpwards={openUpwards}
                          menuContainerRef={menuContainerRef}
                          onToggleMenu={() => setOpenMenuId((prev) => (prev === row.position_id ? null : row.position_id))}
                          onCloseMenu={() => setOpenMenuId(null)}
                          onQuickTrade={onQuickTrade}
                          onConfigureQdii={onConfigureQdii}
                          onMoveAccount={onMoveAccount}
                          onInspectHistory={onInspectHistory}
                          onDeletePosition={onDeletePosition}
                        />
                      </td>
                    </tr>
                  );
                })}
              </tbody>
              <PositionGroupFooterRow label={footerLabel} agg={groupAgg} privacyHidden={privacyHidden} fundEstimateExcluded={groupHasExcluded} />
            </table>
          </div>
        </section>
        );
      })}
      {groups.length >= 2 && isFiltered ? (
        <PositionsGrandTotalCard agg={grandAgg} isFiltered={isFiltered} privacyHidden={privacyHidden} />
      ) : null}
    </div>
  );
}
