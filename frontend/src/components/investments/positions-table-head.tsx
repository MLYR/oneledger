"use client";
// 持仓表格固定列宽 colgroup 与可排序表头组件：按市场/账户分组动态切换首列名称。

import { ArrowDown, ArrowUp, ArrowUpDown } from "lucide-react";
import type { PositionSortKey } from "@/components/investments/positions-filter-bar";

interface PositionsTableHeadProps {
  firstColLabel: string;
  sortKey: PositionSortKey;
  sortDesc: boolean;
  onSortChange: (key: PositionSortKey) => void;
}

const NUMERIC_COLUMNS: ReadonlyArray<{
  key: PositionSortKey;
  label: string;
}> = [
  { key: "latest_price", label: "最新价" },
  { key: "yesterday_pnl", label: "最新已结算" },
  { key: "live_pnl", label: "今日实时" },
  { key: "cost_basis", label: "持仓 / 成本" },
  { key: "market_value", label: "市值 / 仓位" },
  { key: "unrealized_pnl", label: "浮盈亏 / 回本" },
];

export function resolveFirstColLabel(groupBy: "market" | "account", groupKey: string): string {
  if (groupBy === "account") return "持仓名称";
  if (groupKey === "CN_QDII" || groupKey === "CN_FUND") return "基金名称";
  if (groupKey === "CRYPTO") return "币种名称";
  return "股票名称";
}

export function PositionsTableColGroup() {
  return (
    <colgroup>
      <col className="w-[248px]" />
      <col className="w-[114px]" />
      <col className="w-[104px]" />
      <col className="w-[106px]" />
      <col className="w-[138px]" />
      <col className="w-[110px]" />
      <col className="w-[144px]" />
      <col className="w-[68px]" />
      <col className="w-[88px]" />
    </colgroup>
  );
}

function SortableTh({
  label,
  align = "right",
  active,
  sortDesc,
  onClick,
  className = "px-2.5 py-2.5",
}: {
  label: string;
  align?: "left" | "right";
  active: boolean;
  sortDesc: boolean;
  onClick: () => void;
  className?: string;
}) {
  const Icon = !active ? ArrowUpDown : sortDesc ? ArrowDown : ArrowUp;
  return (
    <th
      aria-sort={active ? (sortDesc ? "descending" : "ascending") : "none"}
      className={`whitespace-nowrap ${className} ${align === "right" ? "text-right" : "text-left"}`}
    >
      <button
        type="button"
        onClick={onClick}
        className={`inline-flex items-center gap-1 whitespace-nowrap font-semibold transition-colors hover:text-foreground ${
          align === "right" ? "ml-auto justify-end" : ""
        } ${active ? "text-accent-ink" : "text-muted-foreground"}`}
      >
        <span>{label}</span>
        <Icon className="h-3 w-3 shrink-0" aria-hidden="true" />
      </button>
    </th>
  );
}

export function PositionsTableHead({
  firstColLabel,
  sortKey,
  sortDesc,
  onSortChange,
}: PositionsTableHeadProps) {
  return (
    <thead>
      <tr className="border-b border-border text-[11px] font-semibold text-muted-foreground">
        <SortableTh
          label={firstColLabel}
          align="left"
          active={sortKey === "name"}
          sortDesc={sortDesc}
          className="px-4 py-2.5"
          onClick={() => onSortChange("name")}
        />
        {NUMERIC_COLUMNS.map((col) => {
          const isWeightCol = col.key === "market_value" && sortKey === "weight";
          return (
            <SortableTh
              key={col.key}
              label={col.label}
              active={sortKey === col.key || isWeightCol}
              sortDesc={sortDesc}
              onClick={() => onSortChange(isWeightCol ? "weight" : col.key)}
            />
          );
        })}
        <th className="whitespace-nowrap px-2 py-2.5 text-center">近14日</th>
        <th className="whitespace-nowrap px-3 py-2.5 text-right">操作</th>
      </tr>
    </thead>
  );
}
