"use client";
// 每日交易日收益台账表格：支持结算状态筛选、关键字搜索及日期/盈亏/收益率排序。

import { useMemo, useState } from "react";
import { Search, Table2 } from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { EmptyState } from "@/components/ui/empty-state";
import type { TrendPointOut } from "@/lib/api/dashboard";
import { formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";

interface DailyLedgerTableProps {
  points: TrendPointOut[];
  selectedDate: string | null;
  onSelectDate: (date: string) => void;
  privacyHidden: boolean;
}

const WEEKDAY_NAMES = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"];

// 使用 UTC 零点解析 ISO 日期，避免浏览器跨时区导致星期偏移。
function getWeekdayLabel(isoDate: string): string {
  const dt = new Date(`${isoDate}T00:00:00Z`);
  return WEEKDAY_NAMES[dt.getUTCDay()] ?? "";
}

export function DailyLedgerTable({
  points,
  selectedDate,
  onSelectDate,
  privacyHidden,
}: DailyLedgerTableProps) {
  const [statusFilter, setStatusFilter] = useState<"all" | "settled" | "gain" | "loss">("all");
  const [search, setSearch] = useState("");
  const [sortBy, setSortBy] = useState<"date" | "pnl" | "rate">("date");
  const [sortDesc, setSortDesc] = useState(true);

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    const list = points.filter((p) => {
      // 默认隐藏休市日（non_trading）行，避免无交易波动日干扰搜索与盈亏排行。
      if (p.settlement_status === "non_trading") return false;
      if (statusFilter === "settled" && p.settlement_status !== "settled") return false;
      if (statusFilter === "gain" && Number(p.daily_pnl) <= 0) return false;
      if (statusFilter === "loss" && Number(p.daily_pnl) >= 0) return false;
      if (q) {
        const itemsText = (p.items ?? []).map((i) => `${i.symbol} ${i.name}`).join(" ");
        const hay = `${p.date} ${p.note ?? ""} ${itemsText}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });

    return [...list].sort((a, b) => {
      let diff = 0;
      if (sortBy === "date") {
        diff = a.date.localeCompare(b.date);
      } else if (sortBy === "pnl") {
        diff = Number(a.daily_pnl) - Number(b.daily_pnl);
      } else {
        diff = Number(a.daily_pnl_pct ?? 0) - Number(b.daily_pnl_pct ?? 0);
      }
      return sortDesc ? -diff : diff;
    });
  }, [points, statusFilter, search, sortBy, sortDesc]);

  function toggleSort(col: "date" | "pnl" | "rate") {
    if (sortBy === col) {
      setSortDesc((v) => !v);
    } else {
      setSortBy(col);
      setSortDesc(true);
    }
  }

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
        <div className="ol-segmented">
          {(
            [
              { value: "all", label: "全部" },
              { value: "settled", label: "已结算" },
              { value: "gain", label: "盈利日" },
              { value: "loss", label: "亏损日" },
            ] as const
          ).map((f) => (
            <button
              key={f.value}
              type="button"
              data-active={statusFilter === f.value ? "true" : "false"}
              onClick={() => setStatusFilter(f.value)}
              className="ol-segmented-item"
            >
              {f.label}
            </button>
          ))}
        </div>

        <div className="relative flex items-center">
          <Search
            className="pointer-events-none absolute left-2.5 h-3.5 w-3.5 text-muted-foreground"
            aria-hidden="true"
          />
          <input
            type="search"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="搜索日期、品种或复盘说明..."
            aria-label="搜索每日台账"
            className="ol-input h-8 w-56 pl-8 pr-3 text-xs"
          />
        </div>
      </div>

      {filtered.length === 0 ? (
        <EmptyState icon={Table2} title="暂无匹配的交易日台账" compact />
      ) : (
        <div className="overflow-x-auto rounded-[var(--radius)] border border-border">
          <table className="w-full min-w-[820px] border-collapse text-left text-xs">
            <thead>
              <tr className="border-b border-border bg-surface-subtle text-[11px] font-semibold text-muted-foreground">
                <th className="px-3.5 py-2.5">
                  <button
                    type="button"
                    onClick={() => toggleSort("date")}
                    className="hover:text-foreground"
                  >
                    日期 {sortBy === "date" ? (sortDesc ? "↓" : "↑") : ""}
                  </button>
                </th>
                <th className="px-2.5 py-2.5">结算状态</th>
                <th className="px-2.5 py-2.5 text-right">
                  <button
                    type="button"
                    onClick={() => toggleSort("pnl")}
                    className="hover:text-foreground"
                  >
                    当日总盈亏 {sortBy === "pnl" ? (sortDesc ? "↓" : "↑") : ""}
                  </button>
                </th>
                <th className="px-2.5 py-2.5 text-right">
                  <button
                    type="button"
                    onClick={() => toggleSort("rate")}
                    className="hover:text-foreground"
                  >
                    收益率 {sortBy === "rate" ? (sortDesc ? "↓" : "↑") : ""}
                  </button>
                </th>
                <th className="px-2.5 py-2.5 text-right">A股</th>
                <th className="px-2.5 py-2.5 text-right">QDII/基金</th>
                <th className="px-2.5 py-2.5 text-right">加密资产</th>
                <th className="px-2.5 py-2.5 text-right">累计盈亏</th>
                <th className="px-3.5 py-2.5 text-right">投资组合市值</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-border">
              {filtered.map((pt) => {
                const isSel = selectedDate === pt.date;
                const badgeCls =
                  pt.settlement_status === "pending_qdii"
                    ? "ol-badge ol-badge-warn"
                    : pt.settlement_status === "intraday"
                      ? "ol-badge ol-badge-accent"
                      : "ol-badge";
                const badgeText =
                  pt.settlement_status === "pending_qdii"
                    ? "QDII待公布"
                    : pt.settlement_status === "intraday"
                      ? "盘中"
                      : "已结算";

                return (
                  <tr
                    key={pt.date}
                    onClick={() => onSelectDate(pt.date)}
                    className={`cursor-pointer transition-colors hover:bg-surface-subtle/50 ${
                      isSel ? "bg-accent-soft/60" : ""
                    }`}
                  >
                    <td className="px-3.5 py-2.5 font-mono font-medium text-foreground tabular-nums">
                      {pt.date}{" "}
                      <span className="font-sans text-[11px] text-muted-foreground">
                        {getWeekdayLabel(pt.date)}
                      </span>
                    </td>
                    <td className="px-2.5 py-2.5">
                      <span className={badgeCls}>{badgeText}</span>
                    </td>
                    <td
                      className={`px-2.5 py-2.5 text-right font-bold tabular-nums ${pnlClass(pt.daily_pnl)}`}
                    >
                      {formatSignedMaskedMoney(pt.daily_pnl, privacyHidden)}
                    </td>
                    <td
                      className={`px-2.5 py-2.5 text-right tabular-nums ${pnlClass(pt.daily_pnl_pct)}`}
                    >
                      {pt.daily_pnl_pct ? `${formatSigned(pt.daily_pnl_pct)}%` : "--"}
                    </td>
                    <td className={`px-2.5 py-2.5 text-right tabular-nums ${pnlClass(pt.stock_pnl)}`}>
                      {formatSignedMaskedMoney(pt.stock_pnl, privacyHidden)}
                    </td>
                    <td className={`px-2.5 py-2.5 text-right tabular-nums ${pnlClass(pt.fund_pnl)}`}>
                      {formatSignedMaskedMoney(pt.fund_pnl, privacyHidden)}
                    </td>
                    <td
                      className={`px-2.5 py-2.5 text-right tabular-nums ${pnlClass(pt.crypto_pnl)}`}
                    >
                      {formatSignedMaskedMoney(pt.crypto_pnl ?? "0.00", privacyHidden)}
                    </td>
                    <td
                      className={`px-2.5 py-2.5 text-right font-semibold tabular-nums ${pnlClass(pt.cumulative_pnl)}`}
                    >
                      {formatSignedMaskedMoney(pt.cumulative_pnl ?? "0", privacyHidden)}
                    </td>
                    <td className="px-3.5 py-2.5 text-right text-foreground tabular-nums">
                      {formatMaskedMoney(pt.invest_total, privacyHidden)}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
