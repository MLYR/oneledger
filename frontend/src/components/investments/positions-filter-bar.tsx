"use client";
// 持仓表格筛选与排序工具栏：提供搜索、市场/盈亏筛选及基于 Decimal 字符串比较的多维排序。

import { ArrowDownUp, Search, X } from "lucide-react";
import { UiSelect } from "@/components/ui/ui-select";
import type { PositionItemOut } from "@/lib/api/investments";
import {
  compareDecimalStrings,
  isNegativeDecimal,
  isPositiveDecimal,
} from "@/lib/decimal";

export type PositionMarketFilter = "all" | "CN_STOCK" | "CN_QDII" | "HK_US" | "CRYPTO";
export type PositionPnlFilter = "all" | "gain" | "loss";
export type PositionSortKey =
  | "default"
  | "name"
  | "latest_price"
  | "yesterday_pnl"
  | "live_pnl"
  | "cost_basis"
  | "market_value"
  | "weight"
  | "unrealized_pnl";

export function filterAndSortPositions(
  items: PositionItemOut[],
  opts: {
    query: string;
    marketFilter: PositionMarketFilter;
    pnlFilter: PositionPnlFilter;
    sortKey: PositionSortKey;
    sortDesc: boolean;
  },
): PositionItemOut[] {
  const qLower = opts.query.trim().toLowerCase();
  const list = items.filter((item) => {
    if (qLower) {
      const hay = `${item.name} ${item.symbol} ${item.account_name}`.toLowerCase();
      if (!hay.includes(qLower)) return false;
    }
    if (opts.marketFilter === "CN_STOCK" && item.asset_class !== "CN_STOCK") return false;
    if (
      opts.marketFilter === "CN_QDII" &&
      item.asset_class !== "CN_QDII" &&
      item.asset_class !== "CN_FUND"
    ) {
      return false;
    }
    if (
      opts.marketFilter === "HK_US" &&
      item.asset_class !== "HK_STOCK" &&
      item.asset_class !== "US_STOCK"
    ) {
      return false;
    }
    if (opts.marketFilter === "CRYPTO" && item.asset_class !== "CRYPTO") return false;
    if (opts.pnlFilter === "gain" && !isPositiveDecimal(item.unrealized_pnl_base)) return false;
    if (opts.pnlFilter === "loss" && !isNegativeDecimal(item.unrealized_pnl_base)) return false;
    return true;
  });

  if (opts.sortKey === "default") return list;
  if (opts.sortKey === "name") {
    return [...list].sort((a, b) => {
      const cmp =
        a.name.localeCompare(b.name, "zh-CN") || a.symbol.localeCompare(b.symbol, "en");
      return opts.sortDesc ? -cmp : cmp;
    });
  }

  const rawFor = (it: PositionItemOut): string | null | undefined => {
    if (opts.sortKey === "latest_price") return it.latest_price;
    if (opts.sortKey === "yesterday_pnl") return it.yesterday_pnl_base;
    if (opts.sortKey === "live_pnl") {
      // pending_nav 状态尚无今日净值，视作缺失值沉底排列以免干扰排序
      return it.live_status === "pending_nav" ? null : it.live_pnl_base;
    }
    if (opts.sortKey === "cost_basis") return it.cost_basis_base;
    if (opts.sortKey === "market_value") return it.market_value_base;
    if (opts.sortKey === "weight") return it.weight_pct;
    return it.unrealized_pnl_base;
  };
  return [...list].sort((a, b) => {
    const aRaw = rawFor(a);
    const bRaw = rawFor(b);
    const aMissing = aRaw === null || aRaw === undefined || aRaw === "";
    const bMissing = bRaw === null || bRaw === undefined || bRaw === "";
    if (aMissing && bMissing) return 0;
    if (aMissing) return 1;
    if (bMissing) return -1;
    const cmp = compareDecimalStrings(aRaw, bRaw);
    return opts.sortDesc ? -cmp : cmp;
  });
}

interface PositionsFilterBarProps {
  query: string;
  onQueryChange: (v: string) => void;
  marketFilter: PositionMarketFilter;
  onMarketFilterChange: (v: PositionMarketFilter) => void;
  pnlFilter: PositionPnlFilter;
  onPnlFilterChange: (v: PositionPnlFilter) => void;
  sortKey: PositionSortKey;
  sortDesc: boolean;
  onSortChange: (key: PositionSortKey) => void;
}

const MARKET_OPTS: Array<{ value: PositionMarketFilter; label: string }> = [
  { value: "all", label: "全部市场" },
  { value: "CN_STOCK", label: "A 股" },
  { value: "CN_QDII", label: "QDII/基金" },
  { value: "HK_US", label: "港美股" },
  { value: "CRYPTO", label: "加密" },
];

const SORT_OPTS: Array<{ value: PositionSortKey; label: string }> = [
  { value: "default", label: "默认排序" },
  { value: "name", label: "按名称" },
  { value: "latest_price", label: "按最新价" },
  { value: "yesterday_pnl", label: "按最新结算收益" },
  { value: "live_pnl", label: "按今日实时" },
  { value: "cost_basis", label: "按持仓成本" },
  { value: "market_value", label: "按市值" },
  { value: "weight", label: "按仓位%" },
  { value: "unrealized_pnl", label: "按浮盈亏" },
];

export function PositionsFilterBar({
  query,
  onQueryChange,
  marketFilter,
  onMarketFilterChange,
  pnlFilter,
  onPnlFilterChange,
  sortKey,
  sortDesc,
  onSortChange,
}: PositionsFilterBarProps) {
  return (
    <div className="ol-surface-card flex flex-wrap items-center justify-between gap-2.5 px-4 py-3 text-xs">
      <div className="flex flex-wrap items-center gap-2">
        <div className="relative flex items-center">
          <Search
            className="pointer-events-none absolute left-2.5 h-3.5 w-3.5 text-muted-foreground"
            aria-hidden="true"
          />
          <input
            type="search"
            value={query}
            onChange={(e) => onQueryChange(e.target.value)}
            placeholder="搜索代码、名称或账户..."
            aria-label="筛选持仓标的"
            className="ol-input h-8 w-44 pl-8 pr-7 text-xs sm:w-52"
          />
          {query ? (
            <button
              type="button"
              onClick={() => onQueryChange("")}
              aria-label="清空搜索"
              className="absolute right-2 text-muted-foreground hover:text-foreground"
            >
              <X className="h-3 w-3" aria-hidden="true" />
            </button>
          ) : null}
        </div>

        <div className="flex flex-wrap items-center gap-1">
          {MARKET_OPTS.map((m) => (
            <button
              key={m.value}
              type="button"
              onClick={() => onMarketFilterChange(m.value)}
              className={`rounded-full border px-2.5 py-1 text-[11px] font-medium transition-colors ${
                marketFilter === m.value
                  ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                  : "border-border bg-surface-subtle text-muted-foreground hover:text-foreground"
              }`}
            >
              {m.label}
            </button>
          ))}
        </div>
      </div>

      <div className="flex flex-wrap items-center gap-2">
        <div className="ol-segmented">
          {(
            [
              { value: "all", label: "全盈亏" },
              { value: "gain", label: "仅盈利" },
              { value: "loss", label: "仅亏损" },
            ] as const
          ).map((p) => (
            <button
              key={p.value}
              type="button"
              data-active={pnlFilter === p.value ? "true" : "false"}
              onClick={() => onPnlFilterChange(p.value)}
              className="ol-segmented-item"
            >
              {p.label}
            </button>
          ))}
        </div>

        <div className="inline-flex items-center gap-1">
          <UiSelect
            ariaLabel="排序维度"
            size="sm"
            value={sortKey}
            onValueChange={(v) => onSortChange(v as PositionSortKey)}
            options={SORT_OPTS}
            className="min-w-[112px]"
          />
          {sortKey !== "default" ? (
            <button
              type="button"
              onClick={() => onSortChange(sortKey)}
              aria-label="切换升降序"
              title={sortDesc ? "当前降序，点击切换升序" : "当前升序，点击切换降序"}
              className="ol-tool-btn h-8 px-2"
            >
              <ArrowDownUp className="h-3.5 w-3.5" aria-hidden="true" />
              <span>{sortDesc ? "降" : "升"}</span>
            </button>
          ) : null}
        </div>
      </div>
    </div>
  );
}
