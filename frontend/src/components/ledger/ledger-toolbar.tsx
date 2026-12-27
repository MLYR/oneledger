"use client";
// 记账页工具栏：切换流水/预算/周期模块、步进月份、开关全部历史视图及跳转分类管理。

import Link from "next/link";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { formatMonthCn, shiftMonth } from "@/components/ledger/ledger-month-utils";
import { SegmentedControl } from "@/components/ui/segmented-control";

interface LedgerToolbarProps {
  tab: "timeline" | "budgets" | "recurring";
  onTabChange: (tab: "timeline" | "budgets" | "recurring") => void;
  txTotal: number;
  budgetCount: number;
  activeRecurringCount: number;
  selectedMonth: string;
  onMonthChange: (nextMonth: string) => void;
  isAllHistory: boolean;
  onToggleAllHistory: () => void;
}

export function LedgerToolbar({
  tab,
  onTabChange,
  txTotal,
  budgetCount,
  activeRecurringCount,
  selectedMonth,
  onMonthChange,
  isAllHistory,
  onToggleAllHistory,
}: LedgerToolbarProps) {
  return (
    <div data-ledger-section className="flex flex-wrap items-center justify-between gap-3">
      <SegmentedControl
        ariaLabel="切换记账功能模块"
        value={tab}
        onChange={onTabChange}
        options={[
          { value: "timeline", label: "账单流水", count: txTotal },
          { value: "budgets", label: "月度预算", count: budgetCount },
          { value: "recurring", label: "周期账单", count: activeRecurringCount },
        ]}
      />

      <div className="flex flex-wrap items-center gap-2">
        <div className="inline-flex items-center gap-1 rounded-full border border-border-strong bg-surface px-1 py-0.5 text-xs">
          <button
            type="button"
            aria-label="上一月"
            onClick={() => onMonthChange(shiftMonth(selectedMonth, -1))}
            className="rounded-full p-1 text-muted-foreground hover:bg-surface-hover hover:text-foreground"
          >
            <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
          </button>
          <span className="min-w-[78px] text-center font-semibold text-foreground tabular-nums">
            {formatMonthCn(selectedMonth)}
          </span>
          <button
            type="button"
            aria-label="下一月"
            onClick={() => onMonthChange(shiftMonth(selectedMonth, 1))}
            className="rounded-full p-1 text-muted-foreground hover:bg-surface-hover hover:text-foreground"
          >
            <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
          </button>
        </div>

        {tab === "timeline" ? (
          <button
            type="button"
            aria-pressed={isAllHistory}
            onClick={onToggleAllHistory}
            className={`ol-tool-btn h-8 px-3 text-xs ${
              isAllHistory ? "border-accent-border bg-accent-soft text-accent-ink" : ""
            }`}
          >
            {isAllHistory ? "按月视图" : "全部历史"}
          </button>
        ) : null}

        <Link href="/settings" className="text-xs font-semibold text-accent-ink hover:underline">
          分类管理 →
        </Link>
      </div>
    </div>
  );
}
