"use client";

import { useMemo } from "react";
import { RotateCcw, Search, X } from "lucide-react";
import { DateRangePicker } from "@/components/ui/date-picker";
import { RollingNumber } from "@/components/ui/rolling-number";
import { UiSelect, type UiSelectOption } from "@/components/ui/ui-select";
import type { AccountOut, CategoryTreeOut, TransactionOut } from "@/lib/api/ledger";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { isZeroAmount } from "@/lib/format";

export interface LedgerFilters {
  q: string;
  startDate: string;
  endDate: string;
  accountId: string;
  categoryId: string;
  txType: string;
}

interface LedgerFilterBarProps {
  filters: LedgerFilters;
  onChange: (next: LedgerFilters) => void;
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  transactions: TransactionOut[];
  totalCount: number;
  baseCurrency: string;
  privacyHidden: boolean;
}

export function LedgerFilterBar({
  filters,
  onChange,
  accounts,
  categories,
  transactions,
  totalCount,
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

  const categoryOptions = useMemo<UiSelectOption[]>(() => {
    const opts: UiSelectOption[] = [{ value: "", label: "全部分类" }];
    for (const p of categories) {
      opts.push({ value: p.id, label: p.name, group: p.name });
      for (const ch of p.children ?? []) {
        opts.push({ value: ch.id, label: `${p.name} / ${ch.name}`, group: p.name });
      }
    }
    return opts;
  }, [categories]);

  const pageTotals = useMemo(() => {
    let exp = 0n;
    let inc = 0n;
    for (const tx of transactions) {
      if (tx.source === "investment_link") continue;
      const amt = parseDecimalScaled(tx.amount) ?? 0n;
      if (tx.tx_type === "expense") exp += amt;
      else if (tx.tx_type === "income") inc += amt;
    }
    return {
      expStr: formatScaledDecimal(exp, 2),
      incStr: formatScaledDecimal(inc, 2),
      netStr: formatScaledDecimal(inc - exp, 2),
    };
  }, [transactions]);

  const hasFilter = Boolean(
    filters.q ||
      filters.startDate ||
      filters.endDate ||
      filters.accountId ||
      filters.categoryId ||
      filters.txType,
  );

  return (
    <section className="ol-surface-card space-y-3 p-4 text-xs">
      <div className="grid grid-cols-1 gap-2 sm:grid-cols-2 lg:grid-cols-6">
        <div className="relative flex items-center lg:col-span-2">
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

        <DateRangePicker
          startDate={filters.startDate}
          endDate={filters.endDate}
          allowClear
          ariaLabel="筛选流水日期范围"
          placeholder="全部日期"
          onChange={(r) => onChange({ ...filters, startDate: r.start, endDate: r.end })}
          className="w-full"
        />

        <UiSelect
          ariaLabel="筛选账户"
          value={filters.accountId}
          onValueChange={(v) => onChange({ ...filters, accountId: v })}
          options={accountOptions}
        />

        <UiSelect
          ariaLabel="筛选分类"
          value={filters.categoryId}
          onValueChange={(v) => onChange({ ...filters, categoryId: v })}
          options={categoryOptions}
        />

        <div className="flex items-center gap-1.5">
          <UiSelect
            ariaLabel="筛选类型"
            value={filters.txType}
            onValueChange={(v) => onChange({ ...filters, txType: v })}
            className="flex-1"
            options={[
              { value: "", label: "全部类型" },
              { value: "expense", label: "支出" },
              { value: "income", label: "收入" },
              { value: "transfer", label: "转账" },
            ]}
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
                })
              }
              className="ol-tool-btn h-9 w-9 px-0"
            >
              <RotateCcw className="h-3.5 w-3.5" aria-hidden="true" />
            </button>
          ) : null}
        </div>
      </div>

      {/* Live BigInt Filtered Totals Bar */}
      <div className="ol-metric-well flex flex-wrap items-center justify-between gap-2 px-3.5 py-2 text-xs tabular-nums">
        <span className="text-muted-foreground">
          共匹配 <strong className="text-foreground">{totalCount}</strong> 笔流水（本页{" "}
          {transactions.length} 笔）
        </span>
        <div className="flex flex-wrap items-center gap-4">
          <span>
            本页支出{" "}
            <strong className="text-foreground">
              <RollingNumber value={pageTotals.expStr} hidden={privacyHidden} animateOnMount />
            </strong>
          </span>
          <span>
            本页收入{" "}
            <strong className={isZeroAmount(pageTotals.incStr) ? "text-foreground" : "text-income"}>
              <RollingNumber value={pageTotals.incStr} hidden={privacyHidden} animateOnMount />
            </strong>
          </span>
          <span>
            净结余{" "}
            <strong className="text-foreground">
              <RollingNumber value={pageTotals.netStr} hidden={privacyHidden} animateOnMount signed />{" "}
              {baseCurrency}
            </strong>
          </span>
        </div>
      </div>
    </section>
  );
}
