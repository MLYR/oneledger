"use client";
// 账单流水筛选栏：提供搜索、日期区间、账户/分类/类型/标签筛选及服务端全量合计槽。

import { useMemo } from "react";
import { Hash, RotateCcw, Search, X } from "lucide-react";
import { CategoryCascader } from "@/components/ui/category-cascader";
import { DateRangePicker } from "@/components/ui/date-picker";
import { RollingNumber } from "@/components/ui/rolling-number";
import { UiSelect, type UiSelectOption } from "@/components/ui/ui-select";
import type { AccountOut, CategoryTreeOut } from "@/lib/api/ledger";
import { isZeroAmount } from "@/lib/format";

export interface LedgerFilters {
  q: string;
  startDate: string;
  endDate: string;
  accountId: string;
  categoryId: string;
  txType: string;
  tag: string;
}

interface LedgerFilterBarProps {
  filters: LedgerFilters;
  onChange: (next: LedgerFilters) => void;
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  availableTags: string[];
  totalCount: number;
  filteredExpense: string;
  filteredIncome: string;
  filteredNet: string;
  baseCurrency: string;
  privacyHidden: boolean;
}

export function LedgerFilterBar({
  filters,
  onChange,
  accounts,
  categories,
  availableTags,
  totalCount,
  filteredExpense,
  filteredIncome,
  filteredNet,
  baseCurrency,
  privacyHidden,
}: LedgerFilterBarProps) {
  const accountOptions = useMemo<UiSelectOption[]>(
    () => [
      { value: "", label: "全部账户" },
      ...accounts
        .filter((a) => !a.is_archived)
        .map((a) => ({ value: a.id, label: `${a.name} (${a.currency})` })),
    ],
    [accounts],
  );

  const tagOptions = useMemo<UiSelectOption[]>(() => {
    // 隐藏 transfer/recurring 内部系统标签，仅向用户暴露业务标签
    const uniq = Array.from(
      new Set(
        [...availableTags, ...(filters.tag ? [filters.tag] : [])].filter(
          (t) => t && t !== "transfer" && t !== "recurring",
        ),
      ),
    );
    return [
      { value: "", label: "全部标签" },
      ...uniq.map((t) => ({ value: t, label: `#${t}` })),
    ];
  }, [availableTags, filters.tag]);

  const hasFilter = Boolean(
    filters.q ||
      filters.startDate ||
      filters.endDate ||
      filters.accountId ||
      filters.categoryId ||
      filters.txType ||
      filters.tag,
  );

  return (
    <section className="ol-surface-card space-y-2.5 p-4 text-xs">
      <div className="grid grid-cols-1 gap-2 sm:grid-cols-12">
        <div className="relative flex items-center sm:col-span-6">
          <Search
            className="pointer-events-none absolute left-2.5 h-3.5 w-3.5 text-muted-foreground"
            aria-hidden="true"
          />
          <input
            type="search"
            value={filters.q}
            onChange={(e) => onChange({ ...filters, q: e.target.value })}
            placeholder="搜索备注、商户或关键字..."
            aria-label="搜索记账流水"
            className="ol-input h-9 w-full pr-7 pl-8 text-xs"
          />
          {filters.q ? (
            <button
              type="button"
              aria-label="清空搜索"
              onClick={() => onChange({ ...filters, q: "" })}
              className="absolute right-2 text-muted-foreground hover:text-foreground"
            >
              <X className="h-3.5 w-3.5" aria-hidden="true" />
            </button>
          ) : null}
        </div>

        <div className="flex items-center gap-1.5 sm:col-span-6">
          <DateRangePicker
            startDate={filters.startDate}
            endDate={filters.endDate}
            allowClear
            ariaLabel="筛选流水日期范围"
            placeholder="全部日期"
            onChange={(r) => onChange({ ...filters, startDate: r.start, endDate: r.end })}
            className="flex-1"
          />
          {hasFilter ? (
            <button
              type="button"
              title="重置筛选条件"
              aria-label="重置筛选条件"
              onClick={() =>
                onChange({
                  q: "",
                  startDate: "",
                  endDate: "",
                  accountId: "",
                  categoryId: "",
                  txType: "",
                  tag: "",
                })
              }
              className="ol-tool-btn h-9 w-9 shrink-0 px-0"
            >
              <RotateCcw className="h-3.5 w-3.5" aria-hidden="true" />
            </button>
          ) : null}
        </div>
      </div>

      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <UiSelect
          ariaLabel="筛选账户"
          value={filters.accountId}
          onValueChange={(v) => onChange({ ...filters, accountId: v })}
          options={accountOptions}
        />

        <CategoryCascader
          ariaLabel="筛选分类"
          emptyLabel="全部分类"
          value={filters.categoryId}
          onValueChange={(v) => onChange({ ...filters, categoryId: v })}
          categories={categories}
          flowType={
            filters.txType === "income"
              ? "income"
              : filters.txType === "expense"
                ? "expense"
                : "all"
          }
        />

        <UiSelect
          ariaLabel="筛选类型"
          value={filters.txType}
          onValueChange={(v) => onChange({ ...filters, txType: v })}
          options={[
            { value: "", label: "全部类型" },
            { value: "expense", label: "支出" },
            { value: "income", label: "收入" },
            { value: "transfer", label: "转账" },
          ]}
        />

        <UiSelect
          ariaLabel="筛选标签"
          value={filters.tag}
          onValueChange={(v) => onChange({ ...filters, tag: v })}
          options={tagOptions}
        />
      </div>

      {/* 服务端全量筛选汇总槽（排除 investment_link，按主币种口径返回，非当前页小计） */}
      <div className="ol-metric-well flex flex-wrap items-center justify-between gap-2 px-3.5 py-2 text-xs tabular-nums">
        <div className="flex flex-wrap items-center gap-2 text-muted-foreground">
          <span>
            全量匹配 <strong className="text-foreground">{totalCount}</strong> 笔
          </span>
          {filters.tag ? (
            <button
              type="button"
              onClick={() => onChange({ ...filters, tag: "" })}
              className="ol-badge ol-badge-accent inline-flex items-center gap-1 py-0 text-[11px]"
            >
              <Hash className="h-2.5 w-2.5" aria-hidden="true" />
              <span>{filters.tag}</span>
              <X className="h-2.5 w-2.5" aria-hidden="true" />
            </button>
          ) : null}
        </div>
        <div className="flex flex-wrap items-center gap-3.5">
          <span>
            支出{" "}
            <strong className="text-foreground">
              <RollingNumber value={filteredExpense} hidden={privacyHidden} animateOnMount />
            </strong>
          </span>
          <span>
            收入{" "}
            <strong className={isZeroAmount(filteredIncome) ? "text-foreground" : "text-income"}>
              <RollingNumber value={filteredIncome} hidden={privacyHidden} animateOnMount />
            </strong>
          </span>
          <span>
            净结余{" "}
            <strong className="text-foreground">
              <RollingNumber value={filteredNet} hidden={privacyHidden} animateOnMount signed />{" "}
              {baseCurrency}
            </strong>
          </span>
        </div>
      </div>
    </section>
  );
}
