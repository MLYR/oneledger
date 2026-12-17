"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import {
  ArrowRightLeft,
  Briefcase,
  ChevronDown,
  ChevronRight,
  History,
  MoreHorizontal,
  Plus,
  SlidersHorizontal,
  Trash2,
} from "lucide-react";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { EmptyState } from "@/components/ui/empty-state";
import type { PositionItemOut } from "@/lib/api/investments";
import type { AssetClass } from "@/lib/api/market";
import { formatGroupedDecimal, formatMaskedMoney } from "@/lib/format";

export type GroupByMode = "market" | "account";

interface PositionsTableProps {
  items: PositionItemOut[];
  groupBy: GroupByMode;
  privacyHidden: boolean;
  showFxBreakdown: boolean;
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

export function trimTrailingZeros(value: string, minDecimals = 2): string {
  if (!value.includes(".")) return value;
  const [intPart, fracPart] = value.split(".");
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
  privacyHidden,
  showFxBreakdown,
  onQuickTrade,
  onConfigureQdii,
  onMoveAccount,
  onInspectHistory,
  onDeletePosition,
}: PositionsTableProps) {
  const [expandedRows, setExpandedRows] = useState<Record<string, boolean>>({});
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

  if (items.length === 0) {
    return (
      <div className="ol-surface-card p-5">
        <EmptyState
          icon={Briefcase}
          title="暂无活跃持仓"
          description="点击右上角「录入持仓」即可快速建档或记入买卖流水。"
        />
      </div>
    );
  }

  const toggleRow = (id: string) => {
    setExpandedRows((prev) => ({ ...prev, [id]: !prev[id] }));
  };

  return (
    <div className="space-y-4">
      {groups.map(([groupKey, group]) => (
        <section key={groupKey} className="ol-surface-card">
          <div className="flex items-center justify-between rounded-t-[var(--radius-lg)] border-b border-border bg-surface-subtle/70 px-4 py-3">
            <h3 className="text-xs font-bold tracking-wide text-foreground">
              {group.title}
            </h3>
            <span className="rounded-full border border-border bg-surface px-2.5 py-0.5 text-[11px] font-medium text-muted-foreground tabular-nums">
              {group.rows.length} 项持仓
            </span>
          </div>

          <div className="max-lg:overflow-x-auto">
            <table className="w-full min-w-[680px] border-collapse text-left text-xs">
              <thead>
                <tr className="border-b border-border text-[11px] font-semibold text-muted-foreground">
                  <th className="px-4 py-2.5">标的</th>
                  <th className="px-3 py-2.5 text-right">最新价</th>
                  <th className="px-3 py-2.5 text-right">当日涨跌</th>
                  <th className="px-3 py-2.5 text-right">持仓 / 均价</th>
                  <th className="px-3 py-2.5 text-right">市值 ({group.rows[0]?.base_currency})</th>
                  <th className="px-3 py-2.5 text-right">浮动盈亏</th>
                  <th className="px-4 py-2.5 text-right">操作</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-border">
                {group.rows.map((row, rowIdx) => {
                  const isExpanded = showFxBreakdown || Boolean(expandedRows[row.position_id]);
                  const isForeign = row.currency !== row.base_currency;
                  const openUpwards = group.rows.length >= 2 && rowIdx >= group.rows.length - 1;
                  return (
                    <tr key={row.position_id} className="align-top transition-colors hover:bg-surface-subtle/40">
                      <td className="px-4 py-3">
                        <div className="flex items-start gap-1.5">
                          <button
                            type="button"
                            onClick={() => toggleRow(row.position_id)}
                            aria-label={`展开 ${row.name} 盈亏与汇率拆解`}
                            aria-expanded={isExpanded}
                            className="-ml-1 rounded p-1 text-muted-foreground hover:bg-surface-subtle hover:text-foreground"
                          >
                            {isExpanded ? (
                              <ChevronDown className="h-3.5 w-3.5" aria-hidden="true" />
                            ) : (
                              <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
                            )}
                          </button>
                          <div className="min-w-0">
                            <div className="flex flex-wrap items-center gap-1.5">
                              <span className="text-[13px] font-semibold text-foreground">{row.name}</span>
                              {row.stale ? (
                                <span
                                  title="当前命中降级缓存或成本兜底价"
                                  className="inline-block h-1.5 w-1.5 rounded-full bg-warning"
                                />
                              ) : null}
                            </div>
                            <div className="mt-0.5 flex flex-wrap items-center gap-1.5 text-[11px] text-muted-foreground">
                              <span className="font-mono tabular-nums">{row.symbol}</span>
                              <span>·</span>
                              <span>{groupBy === "market" ? row.account_name : MARKET_LABELS[row.asset_class]}</span>
                              <span>·</span>
                              <span>{row.currency}</span>
                            </div>

                            {isExpanded ? (
                              <div className="ol-metric-well mt-2 space-y-1 px-3 py-2 text-[11px] text-muted-foreground">
                                <div className="flex flex-wrap items-center justify-between gap-3">
                                  <span>标的涨跌贡献</span>
                                  <span className={`font-medium tabular-nums ${pnlClass(row.asset_pnl_base)}`}>
                                    {maskAmount(formatSigned(row.asset_pnl_base), privacyHidden)}
                                  </span>
                                </div>
                                <div className="flex flex-wrap items-center justify-between gap-3">
                                  <span>汇率波动贡献</span>
                                  <span className={`font-medium tabular-nums ${pnlClass(row.fx_pnl_base)}`}>
                                    {maskAmount(formatSigned(row.fx_pnl_base), privacyHidden)}
                                  </span>
                                </div>
                                {isForeign ? (
                                  <div className="flex flex-wrap items-center justify-between gap-3 border-t border-border pt-1">
                                    <span>建仓均汇 → 现汇</span>
                                    <span className="tabular-nums text-foreground">
                                      {trimTrailingZeros(row.avg_cost_fx, 4)} → {trimTrailingZeros(row.current_fx_rate, 4)}
                                    </span>
                                  </div>
                                ) : null}
                                <div className="flex flex-wrap items-center justify-between gap-3 border-t border-border pt-1">
                                  <span>已实现 / 分红</span>
                                  <span className="tabular-nums text-foreground">
                                    {maskAmount(formatSigned(row.realized_pnl_base), privacyHidden)} /{" "}
                                    {maskAmount(row.dividend_total_base, privacyHidden)}
                                  </span>
                                </div>
                              </div>
                            ) : null}
                          </div>
                        </div>
                      </td>

                      <td className="px-3 py-3 text-right">
                        <div className="inline-flex items-center justify-end gap-1.5">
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
                            onConfigureClick={
                              row.asset_class === "CN_QDII"
                                ? () => onConfigureQdii(row)
                                : undefined
                            }
                          />
                        </div>
                        <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                          {row.currency}
                        </div>
                      </td>

                      <td className="px-3 py-3 text-right">
                        <div className={`font-medium tabular-nums ${pnlClass(row.change_pct)}`}>
                          {row.change_pct ? `${formatSigned(row.change_pct)}%` : "--"}
                        </div>
                        <div className={`mt-0.5 text-[11px] tabular-nums ${pnlClass(row.today_pnl_base)}`}>
                          {maskAmount(formatSigned(row.today_pnl_base), privacyHidden)}
                        </div>
                      </td>

                      <td className="px-3 py-3 text-right">
                        <div className="font-medium text-foreground tabular-nums">
                          {maskAmount(trimTrailingZeros(row.quantity, 0), privacyHidden)}
                        </div>
                        <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                          均价 {formatGroupedDecimal(trimTrailingZeros(row.avg_cost, 2))}
                        </div>
                      </td>

                      <td className="px-3 py-3 text-right">
                        <div className="font-semibold text-foreground tabular-nums">
                          {maskAmount(row.market_value_base, privacyHidden)}
                        </div>
                        {isForeign ? (
                          <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                            {maskAmount(row.market_value_native, privacyHidden)} {row.currency}
                          </div>
                        ) : null}
                      </td>

                      <td className="px-3 py-3 text-right">
                        <div className={`font-semibold tabular-nums ${pnlClass(row.unrealized_pnl_base)}`}>
                          {maskAmount(formatSigned(row.unrealized_pnl_base), privacyHidden)}
                        </div>
                        <div className={`mt-0.5 text-[11px] tabular-nums ${pnlClass(row.unrealized_pnl_pct)}`}>
                          {row.unrealized_pnl_pct ? `${formatSigned(row.unrealized_pnl_pct)}%` : "--"}
                        </div>
                      </td>

                      <td className="px-4 py-3 text-right">
                        <div
                          ref={openMenuId === row.position_id ? menuContainerRef : null}
                          className="relative inline-flex items-center justify-end gap-1.5"
                        >
                          <button
                            type="button"
                            onClick={() => onQuickTrade(row)}
                            aria-label={`为 ${row.name} 录入交易`}
                            title="加仓 / 卖出 / 分红"
                            className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink sm:h-7 sm:w-7"
                          >
                            <Plus className="h-3.5 w-3.5" aria-hidden="true" />
                          </button>
                          {row.asset_class === "CN_QDII" ? (
                            <button
                              type="button"
                              onClick={() => onConfigureQdii(row)}
                              aria-label={`配置 ${row.name} QDII 估值映射`}
                              title="QDII 估值映射配置"
                              className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink sm:h-7 sm:w-7"
                            >
                              <SlidersHorizontal className="h-3.5 w-3.5" aria-hidden="true" />
                            </button>
                          ) : null}
                          <button
                            type="button"
                            onClick={(e) => {
                              e.stopPropagation();
                              setOpenMenuId((prev) =>
                                prev === row.position_id ? null : row.position_id,
                              );
                            }}
                            aria-label={`${row.name} 更多操作`}
                            aria-expanded={openMenuId === row.position_id}
                            className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink sm:h-7 sm:w-7"
                          >
                            <MoreHorizontal className="h-3.5 w-3.5" aria-hidden="true" />
                          </button>

                          {openMenuId === row.position_id ? (
                            <div
                              role="menu"
                              className={`ol-dialog-panel absolute right-0 z-30 w-44 p-1.5 text-left text-xs ${
                                openUpwards ? "bottom-full mb-1.5" : "top-full mt-1.5"
                              }`}
                            >
                              <button
                                type="button"
                                role="menuitem"
                                onClick={() => {
                                  setOpenMenuId(null);
                                  onMoveAccount(row);
                                }}
                                className="flex w-full items-center gap-2 rounded-[var(--radius-sm)] px-2.5 py-2 text-foreground hover:bg-accent-soft hover:text-accent-ink"
                              >
                                <ArrowRightLeft className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                                <span>迁移到其他账户</span>
                              </button>
                              <button
                                type="button"
                                role="menuitem"
                                onClick={() => {
                                  setOpenMenuId(null);
                                  onInspectHistory(row);
                                }}
                                className="flex w-full items-center gap-2 rounded-[var(--radius-sm)] px-2.5 py-2 text-foreground hover:bg-accent-soft hover:text-accent-ink"
                              >
                                <History className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                                <span>编辑 / 查看流水</span>
                              </button>
                              <div className="my-1 border-t border-border" />
                              <button
                                type="button"
                                role="menuitem"
                                onClick={() => {
                                  setOpenMenuId(null);
                                  onDeletePosition(row);
                                }}
                                className="flex w-full items-center gap-2 rounded-[var(--radius-sm)] px-2.5 py-2 text-danger hover:bg-danger-soft"
                              >
                                <Trash2 className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                                <span>删除该持仓</span>
                              </button>
                            </div>
                          ) : null}
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </section>
      ))}
    </div>
  );
}
