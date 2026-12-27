"use client";
// 总资产选中日全资产明细：展示当日资产负债构成、日常收支流水及持仓盈亏穿透入口。

import { useEffect, useMemo, useState } from "react";
import { ArrowDownLeft, ArrowLeftRight, ArrowUpRight, ChevronRight } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import { type TrendPointOut } from "@/lib/api/dashboard";
import {
  type AccountOut,
  type CategoryTreeOut,
  type TransactionOut,
  listAccounts,
  listCategories,
  listTransactions,
} from "@/lib/api/ledger";
import {
  formatLocalClockTime,
  formatMaskedMoney,
  formatSignedMaskedMoney,
  isZeroAmount,
} from "@/lib/format";

interface NetWorthDayDetailProps {
  point: TrendPointOut | null;
  baseCurrency: string;
  privacyHidden: boolean;
  symbolToPositionId: Record<string, string>;
  onOpenPositionDetail: (positionId: string) => void;
}

function flattenCategoryNames(trees: CategoryTreeOut[]): Record<string, string> {
  const map: Record<string, string> = {};
  for (const root of trees) {
    map[root.id] = root.name;
    for (const child of root.children ?? []) {
      map[child.id] = `${root.name} · ${child.name}`;
    }
  }
  return map;
}

export function NetWorthDayDetail({
  point,
  baseCurrency,
  privacyHidden,
  symbolToPositionId,
  onOpenPositionDetail,
}: NetWorthDayDetailProps) {
  const [txs, setTxs] = useState<TransactionOut[]>([]);
  const [txLoading, setTxLoading] = useState(false);
  const [accNameMap, setAccNameMap] = useState<Record<string, string>>({});
  const [catNameMap, setCatNameMap] = useState<Record<string, string>>({});

  useEffect(() => {
    let active = true;
    Promise.all([listAccounts(true).catch(() => [] as AccountOut[]), listCategories().catch(() => [] as CategoryTreeOut[])]).then(
      ([accs, cats]) => {
        if (!active) return;
        const aMap: Record<string, string> = {};
        for (const a of accs) aMap[a.id] = a.name;
        setAccNameMap(aMap);
        setCatNameMap(flattenCategoryNames(cats));
      },
    );
    return () => {
      active = false;
    };
  }, []);

  const selectedDate = point?.date ?? null;

  useEffect(() => {
    if (!selectedDate) {
      setTxs([]);
      return;
    }
    let active = true;
    setTxLoading(true);
    // 按东八区当日起止时间拉取流水并排除 investment_link，防止与右侧投资盈亏重复展示。
    listTransactions({
      start: `${selectedDate}T00:00:00+08:00`,
      end: `${selectedDate}T23:59:59+08:00`,
      page_size: 100,
    })
      .then((res) => {
        if (!active) return;
        const filtered = (res.items ?? []).filter((t) => t.source !== "investment_link");
        setTxs(filtered);
      })
      .catch(() => {
        if (active) setTxs([]);
      })
      .finally(() => {
        if (active) setTxLoading(false);
      });
    return () => {
      active = false;
    };
  }, [selectedDate]);

  // 按盈亏绝对值降序排列，优先呈现对当日净资产波动贡献最大的持仓。
  const sortedHoldings = useMemo(() => {
    if (!point?.items) return [];
    return [...point.items].sort(
      (a, b) => Math.abs(Number(b.pnl_base)) - Math.abs(Number(a.pnl_base)),
    );
  }, [point]);

  if (!point) {
    return (
      <section className="ol-surface-card p-5 text-sm text-muted-foreground">
        点击日历任意日期查看当日总资产构成、收支流水与持仓盈亏明细。
      </section>
    );
  }

  const statusBadge = !point.has_full_net_worth
    ? { label: "仅投资记录", cls: "border-border bg-secondary/70 text-muted-foreground" }
    : point.settlement_status === "pending_qdii"
      ? { label: "QDII 待公布", cls: "border-warning/35 bg-warning/10 text-warning" }
      : point.settlement_status === "intraday"
        ? { label: "盘中估算", cls: "border-primary/35 bg-primary/10 text-accent-ink" }
        : point.settlement_status === "non_trading"
          ? { label: "休市日", cls: "border-border bg-secondary/70 text-muted-foreground" }
          : { label: "已完整结算", cls: "border-success/35 bg-success/10 text-success" };

  return (
    <section className="ol-surface-card space-y-5 p-5">
      {/* 头部日期与总净资产概览 */}
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border/60 pb-4">
        <div className="flex flex-wrap items-center gap-2.5">
          <h3 className="text-[15px] font-bold text-foreground tabular-nums">
            {point.date} 全资产明细
          </h3>
          <span
            className={`inline-flex items-center rounded-full border px-2 py-0.5 text-[11px] font-medium ${statusBadge.cls}`}
          >
            {statusBadge.label}
          </span>
          {!point.has_full_net_worth ? (
            <span className="text-xs text-muted-foreground">
              该日期早于全资产建账日，仅含投资市值与盈亏
            </span>
          ) : null}
        </div>
        <div className="flex items-baseline gap-3 tabular-nums">
          <div className="text-right">
            <div className="text-[11px] text-muted-foreground">
              当日总净资产 ({baseCurrency})
            </div>
            <div className="text-xl font-bold text-foreground">
              {point.has_full_net_worth
                ? formatMaskedMoney(point.net_worth, privacyHidden)
                : "--"}
            </div>
          </div>
          {point.has_full_net_worth && point.net_worth_delta !== null && point.net_worth_delta !== undefined ? (
            <span
              className={`rounded-md bg-secondary/60 px-2 py-0.5 text-xs font-semibold ${pnlClass(point.net_worth_delta)}`}
            >
              较前日 {formatSignedMaskedMoney(point.net_worth_delta, privacyHidden)}
            </span>
          ) : null}
        </div>
      </div>

      {/* 资产构成与变动驱动指标条 */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-6">
        <div className="rounded-[var(--radius-sm)] border border-border/60 bg-secondary/35 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">现金及账户</div>
          <div className="mt-1 text-sm font-semibold text-foreground tabular-nums">
            {point.has_full_net_worth ? formatMaskedMoney(point.cash_total, privacyHidden) : "--"}
          </div>
        </div>
        <div className="rounded-[var(--radius-sm)] border border-border/60 bg-secondary/35 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">投资市值</div>
          <div className="mt-1 text-sm font-semibold text-foreground tabular-nums">
            {formatMaskedMoney(point.invest_total, privacyHidden)}
          </div>
        </div>
        <div className="rounded-[var(--radius-sm)] border border-border/60 bg-secondary/35 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">负债合计</div>
          <div className="mt-1 text-sm font-semibold text-foreground tabular-nums">
            {point.has_full_net_worth
              ? formatMaskedMoney(point.liability_total, privacyHidden)
              : "--"}
          </div>
        </div>
        <div className="rounded-[var(--radius-sm)] border border-border/60 bg-secondary/35 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">当日投资盈亏</div>
          <div
            className={`mt-1 text-sm font-semibold tabular-nums ${
              isZeroAmount(point.daily_pnl) ? "text-muted-foreground" : pnlClass(point.daily_pnl)
            }`}
          >
            {isZeroAmount(point.daily_pnl)
              ? "0.00"
              : formatSignedMaskedMoney(point.daily_pnl, privacyHidden)}
          </div>
        </div>
        <div className="rounded-[var(--radius-sm)] border border-border/60 bg-secondary/35 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">当日收入</div>
          <div
            className={`mt-1 text-sm font-semibold tabular-nums ${
              isZeroAmount(point.daily_income) ? "text-muted-foreground" : "text-success"
            }`}
          >
            {isZeroAmount(point.daily_income)
              ? "0.00"
              : `+${formatMaskedMoney(point.daily_income, privacyHidden)}`}
          </div>
        </div>
        <div className="rounded-[var(--radius-sm)] border border-border/60 bg-secondary/35 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">当日支出</div>
          <div
            className={`mt-1 text-sm font-semibold tabular-nums ${
              isZeroAmount(point.daily_expense) ? "text-muted-foreground" : "text-foreground"
            }`}
          >
            {isZeroAmount(point.daily_expense)
              ? "0.00"
              : `-${formatMaskedMoney(point.daily_expense, privacyHidden)}`}
          </div>
        </div>
      </div>

      {/* 双栏下钻：日常收支流水 + 持仓盈亏明细 */}
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        {/* 左侧：当日收支流水 */}
        <div className="rounded-[var(--radius-sm)] border border-border/60 bg-secondary/20 p-3.5">
          <div className="mb-2.5 flex items-center justify-between">
            <span className="text-xs font-semibold text-foreground">当日收支流水</span>
            <span className="text-[11px] text-muted-foreground tabular-nums">
              {txLoading ? "加载中..." : `${txs.length} 笔`}
            </span>
          </div>
          {txLoading ? (
            <div className="space-y-2 py-2">
              <div className="h-9 rounded-md bg-secondary/60 shimmer-line" />
              <div className="h-9 rounded-md bg-secondary/60 shimmer-line" />
            </div>
          ) : txs.length === 0 ? (
            <div className="py-6 text-center text-xs text-muted-foreground">
              当日无记账收支流水
            </div>
          ) : (
            <div className="max-h-[280px] space-y-1.5 overflow-y-auto pr-1">
              {txs.map((tx) => {
                const isInc = tx.tx_type === "income";
                const isTransfer = tx.tx_type === "transfer";
                const catLabel = tx.category_id ? catNameMap[tx.category_id] : null;
                const srcName = accNameMap[tx.account_id] ?? "账户";
                const dstName = tx.to_account_id ? accNameMap[tx.to_account_id] : null;
                const title = isTransfer
                  ? `${srcName} → ${dstName ?? "转入账户"}`
                  : tx.note?.trim() || catLabel || (isInc ? "收入" : "支出");
                const sub = isTransfer
                  ? "账户转账"
                  : [catLabel, srcName, formatLocalClockTime(tx.occurred_at)]
                      .filter(Boolean)
                      .join(" · ");
                return (
                  <div
                    key={tx.id}
                    className="flex items-center justify-between gap-3 rounded-lg border border-border/50 bg-card/60 px-3 py-2 text-xs"
                  >
                    <div className="flex min-w-0 items-center gap-2.5">
                      <span
                        className={`inline-flex h-6 w-6 shrink-0 items-center justify-center rounded-full ${
                          isInc
                            ? "bg-success/15 text-success"
                            : isTransfer
                              ? "bg-primary/15 text-accent-ink"
                              : "bg-secondary text-muted-foreground"
                        }`}
                      >
                        {isInc ? (
                          <ArrowDownLeft className="h-3.5 w-3.5" aria-hidden="true" />
                        ) : isTransfer ? (
                          <ArrowLeftRight className="h-3.5 w-3.5" aria-hidden="true" />
                        ) : (
                          <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                        )}
                      </span>
                      <div className="min-w-0">
                        <div className="truncate font-medium text-foreground">{title}</div>
                        <div className="truncate text-[11px] text-muted-foreground">{sub}</div>
                      </div>
                    </div>
                    <div
                      className={`shrink-0 font-semibold tabular-nums ${
                        isInc
                          ? "text-success"
                          : isTransfer
                            ? "text-muted-foreground"
                            : "text-foreground"
                      }`}
                    >
                      {isInc ? "+" : isTransfer ? "" : "-"}
                      {formatMaskedMoney(tx.amount, privacyHidden)}
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>

        {/* 右侧：当日持仓盈亏归因 */}
        <div className="rounded-[var(--radius-sm)] border border-border/60 bg-secondary/20 p-3.5">
          <div className="mb-2.5 flex items-center justify-between">
            <span className="text-xs font-semibold text-foreground">当日持仓盈亏明细</span>
            <span className="text-[11px] text-muted-foreground tabular-nums">
              {sortedHoldings.length} 只持仓
            </span>
          </div>
          {sortedHoldings.length === 0 ? (
            <div className="py-6 text-center text-xs text-muted-foreground">
              当日无持仓盈亏记录
            </div>
          ) : (
            <div className="max-h-[280px] space-y-1.5 overflow-y-auto pr-1">
              {sortedHoldings.map((it) => {
                const pid = symbolToPositionId[it.symbol.toUpperCase()];
                const clickable = Boolean(pid);
                const zeroPnl = isZeroAmount(it.pnl_base);
                return (
                  <button
                    key={it.symbol}
                    type="button"
                    disabled={!clickable}
                    onClick={() => pid && onOpenPositionDetail(pid)}
                    className={`flex w-full items-center justify-between gap-3 rounded-lg border border-border/50 bg-card/60 px-3 py-2 text-left text-xs transition-colors ${
                      clickable ? "cursor-pointer hover:border-primary/45 hover:bg-card" : "cursor-default"
                    }`}
                  >
                    <div className="min-w-0">
                      <div className="truncate font-medium text-foreground">{it.name}</div>
                      <div className="text-[11px] text-muted-foreground tabular-nums">
                        {it.symbol}
                        {it.market_value_base
                          ? ` · 市值 ${formatMaskedMoney(it.market_value_base, privacyHidden)}`
                          : ""}
                      </div>
                    </div>
                    <div className="flex shrink-0 items-center gap-1.5 tabular-nums">
                      <div className="text-right">
                        <div
                          className={`font-semibold ${
                            zeroPnl ? "text-muted-foreground" : pnlClass(it.pnl_base)
                          }`}
                        >
                          {zeroPnl
                            ? "0.00"
                            : formatSignedMaskedMoney(it.pnl_base, privacyHidden)}
                        </div>
                        {it.change_pct ? (
                          <div className="text-[10px] text-muted-foreground">
                            {Number(it.change_pct) > 0 ? `+${it.change_pct}%` : `${it.change_pct}%`}
                          </div>
                        ) : null}
                      </div>
                      {clickable ? (
                        <ChevronRight className="h-3.5 w-3.5 text-muted-foreground" aria-hidden="true" />
                      ) : null}
                    </div>
                  </button>
                );
              })}
            </div>
          )}
        </div>
      </div>
    </section>
  );
}
