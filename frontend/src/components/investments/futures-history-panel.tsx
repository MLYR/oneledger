"use client";
// 合约历史买卖成交与资金流水（已实现盈亏/资金费率/手续费）筛选分页及汇总面板。

import { useCallback, useEffect, useState } from "react";
import { ChevronLeft, ChevronRight, History, ReceiptText } from "lucide-react";
import {
  formatFuturesAction,
  formatIncomeType,
  rangeDaysToStartDate,
} from "@/components/investments/futures-format";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import { EmptyState } from "@/components/ui/empty-state";
import { UiSelect } from "@/components/ui/ui-select";
import { ApiError } from "@/lib/api/client";
import {
  type FuturesIncomePageOut,
  type FuturesTradePageOut,
  fetchFuturesIncomes,
  fetchFuturesTrades,
} from "@/lib/api/exchanges";
import {
  formatLocalMonthDayTime,
  formatMaskedMoney,
  formatSignedMaskedMoney,
} from "@/lib/format";

// 使用哨兵值代替空字符串，规避 Radix SelectItem 禁止传 value="" 的限制
const ALL_SENTINEL = "__ALL__";
const PAGE_SIZE = 20;

interface FuturesHistoryPanelProps {
  mode: "trades" | "incomes";
  connectionId?: string;
  baseCurrency: string;
  privacyHidden: boolean;
  refreshTick?: number;
}

export function FuturesHistoryPanel({
  mode,
  connectionId,
  baseCurrency,
  privacyHidden,
  refreshTick = 0,
}: FuturesHistoryPanelProps) {
  const [symbol, setSymbol] = useState(ALL_SENTINEL);
  const [filterKey, setFilterKey] = useState(ALL_SENTINEL);
  const [rangeDays, setRangeDays] = useState<number | null>(30);
  const [page, setPage] = useState(1);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [tradesPage, setTradesPage] = useState<FuturesTradePageOut | null>(null);
  const [incomesPage, setIncomesPage] = useState<FuturesIncomePageOut | null>(null);

  useEffect(() => {
    // 在成交历史与资金流水间切换时重置子类型筛选与页码，避免携带跨模式无效参数
    setFilterKey(ALL_SENTINEL);
    setPage(1);
  }, [mode]);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    const startDate = rangeDaysToStartDate(rangeDays);
    const sym = symbol === ALL_SENTINEL ? undefined : symbol;
    const fk = filterKey === ALL_SENTINEL ? undefined : filterKey;
    try {
      if (mode === "trades") {
        setTradesPage(
          await fetchFuturesTrades({
            connectionId,
            symbol: sym,
            side: fk,
            startDate,
            page,
            pageSize: PAGE_SIZE,
          }),
        );
      } else {
        setIncomesPage(
          await fetchFuturesIncomes({
            connectionId,
            symbol: sym,
            incomeType: fk,
            startDate,
            page,
            pageSize: PAGE_SIZE,
          }),
        );
      }
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "加载合约历史记录失败");
    } finally {
      setLoading(false);
    }
  }, [mode, connectionId, symbol, filterKey, rangeDays, page]);

  useEffect(() => {
    void load();
  }, [load, refreshTick]);

  const symbols = (mode === "trades" ? tradesPage?.symbols : incomesPage?.symbols) ?? [];
  const total = (mode === "trades" ? tradesPage?.total : incomesPage?.total) ?? 0;
  const totalPages = Math.max(1, Math.ceil(total / PAGE_SIZE));

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2.5">
        <div className="flex flex-wrap items-center gap-2">
          <div className="w-[156px]">
            <UiSelect
              ariaLabel="筛选合约代码"
              value={symbol}
              onValueChange={(v) => { setSymbol(v); setPage(1); }}
              options={[
                { value: ALL_SENTINEL, label: "全部合约" },
                ...symbols.map((s) => ({ value: s, label: s })),
              ]}
            />
          </div>
          <div className="w-[144px]">
            <UiSelect
              ariaLabel={mode === "trades" ? "筛选成交方向" : "筛选流水类型"}
              value={filterKey}
              onValueChange={(v) => { setFilterKey(v); setPage(1); }}
              options={
                mode === "trades"
                  ? [
                      { value: ALL_SENTINEL, label: "全部方向" },
                      { value: "BUY", label: "买入 (开多/平空)" },
                      { value: "SELL", label: "卖出 (平多/开空)" },
                    ]
                  : [
                      { value: ALL_SENTINEL, label: "全部类型" },
                      { value: "REALIZED_PNL", label: "已实现盈亏" },
                      { value: "FUNDING_FEE", label: "资金费率" },
                      { value: "COMMISSION", label: "手续费" },
                      { value: "TRANSFER", label: "划转" },
                    ]
              }
            />
          </div>
        </div>

        <div className="flex items-center gap-1">
          {[
            { label: "7天", days: 7 },
            { label: "30天", days: 30 },
            { label: "全部", days: null },
          ].map((opt) => (
            <button
              key={opt.label}
              type="button"
              onClick={() => { setRangeDays(opt.days); setPage(1); }}
              className={`ol-tool-btn h-8 px-3 text-xs ${
                rangeDays === opt.days
                  ? "border-accent-border bg-accent-soft text-accent-ink"
                  : ""
              }`}
            >
              {opt.label}
            </button>
          ))}
        </div>
      </div>

      {mode === "trades" && tradesPage ? (
        <div className="ol-metric-well grid grid-cols-2 gap-3 px-4 py-3 text-xs sm:grid-cols-4 tabular-nums">
          <div>
            <div className="text-[11px] text-muted-foreground">成交笔数</div>
            <div className="mt-0.5 text-sm font-bold text-foreground">{tradesPage.summary.total_count} 笔</div>
          </div>
          <div>
            <div className="text-[11px] text-muted-foreground">总成交额 (USD)</div>
            <div className="mt-0.5 text-sm font-bold text-foreground">
              ${formatMaskedMoney(tradesPage.summary.total_quote_usd, privacyHidden)}
            </div>
          </div>
          <div>
            <div className="text-[11px] text-muted-foreground">已实现盈亏 ({baseCurrency})</div>
            <div className={`mt-0.5 text-sm font-bold ${pnlClass(tradesPage.summary.total_realized_pnl_base)}`}>
              {formatSignedMaskedMoney(tradesPage.summary.total_realized_pnl_base, privacyHidden)}
            </div>
          </div>
          <div>
            <div className="text-[11px] text-muted-foreground">总手续费 (USD)</div>
            <div className="mt-0.5 text-sm font-bold text-foreground">
              ${formatMaskedMoney(tradesPage.summary.total_commission_usd, privacyHidden)}
            </div>
          </div>
        </div>
      ) : mode === "incomes" && incomesPage ? (
        <div className="ol-metric-well grid grid-cols-2 gap-3 px-4 py-3 text-xs sm:grid-cols-4 tabular-nums">
          <div>
            <div className="text-[11px] text-muted-foreground">已实现盈亏 (USD)</div>
            <div className={`mt-0.5 text-sm font-bold ${pnlClass(incomesPage.summary.realized_pnl_usd)}`}>
              ${formatSignedMaskedMoney(incomesPage.summary.realized_pnl_usd, privacyHidden)}
            </div>
          </div>
          <div>
            <div className="text-[11px] text-muted-foreground">资金费率净额 (USD)</div>
            <div className={`mt-0.5 text-sm font-bold ${pnlClass(incomesPage.summary.funding_fee_usd)}`}>
              ${formatSignedMaskedMoney(incomesPage.summary.funding_fee_usd, privacyHidden)}
            </div>
          </div>
          <div>
            <div className="text-[11px] text-muted-foreground">总手续费 (USD)</div>
            <div className={`mt-0.5 text-sm font-bold ${pnlClass(incomesPage.summary.commission_usd)}`}>
              ${formatSignedMaskedMoney(incomesPage.summary.commission_usd, privacyHidden)}
            </div>
          </div>
          <div>
            <div className="text-[11px] text-muted-foreground">净收益 ({baseCurrency})</div>
            <div className={`mt-0.5 text-sm font-bold ${pnlClass(incomesPage.summary.net_pnl_base)}`}>
              {formatSignedMaskedMoney(incomesPage.summary.net_pnl_base, privacyHidden)}
            </div>
          </div>
        </div>
      ) : null}

      {error ? (
        <div className="rounded-[var(--radius-sm)] border border-danger-border bg-danger-soft px-3 py-2 text-xs text-danger">
          {error}
        </div>
      ) : null}

      <div className="ol-surface-card overflow-hidden">
        {loading ? (
          <div className="p-8 text-center text-xs text-muted-foreground">正在加载历史记录...</div>
        ) : mode === "trades" ? (
          (tradesPage?.items?.length ?? 0) === 0 ? (
            <div className="p-8">
              <EmptyState icon={History} title="暂无合约买卖成交记录" description="点击「立即同步币安」将自动按 7 天切片回溯最近 28 天历史成交。" compact />
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full min-w-[780px] text-left text-xs">
                <thead className="border-b border-border-strong bg-surface-subtle text-[11px] text-muted-foreground">
                  <tr>
                    <th className="px-4 py-2.5 font-medium">时间</th>
                    <th className="px-3 py-2.5 font-medium">合约 / 动作</th>
                    <th className="px-3 py-2.5 text-right font-medium">成交价</th>
                    <th className="px-3 py-2.5 text-right font-medium">数量</th>
                    <th className="px-3 py-2.5 text-right font-medium">成交额 (USD)</th>
                    <th className="px-3 py-2.5 text-right font-medium">手续费</th>
                    <th className="px-4 py-2.5 text-right font-medium">已实现盈亏</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-border tabular-nums">
                  {(tradesPage?.items ?? []).map((t) => {
                    const act = formatFuturesAction(t.side, t.position_side);
                    return (
                      <tr key={t.id} className="hover:bg-surface-hover">
                        <td className="px-4 py-2.5 font-mono text-[11px] text-muted-foreground">
                          {formatLocalMonthDayTime(t.traded_at)}
                        </td>
                        <td className="px-3 py-2.5">
                          <div className="flex items-center gap-1.5">
                            <span className="font-mono font-semibold text-foreground">{t.symbol}</span>
                            <span className={`ol-badge py-0 text-[10px] font-semibold ${act.isLongBias ? "text-pnl-up" : "text-pnl-down"}`}>
                              {act.label}
                            </span>
                            <span className="text-[10px] text-muted-foreground">{t.is_maker ? "挂单" : "吃单"}</span>
                          </div>
                        </td>
                        <td className="px-3 py-2.5 text-right font-mono text-foreground">{trimTrailingZeros(t.price, 2)}</td>
                        <td className="px-3 py-2.5 text-right font-mono text-foreground">{trimTrailingZeros(t.qty, 2)}</td>
                        <td className="px-3 py-2.5 text-right text-foreground">${formatMaskedMoney(t.quote_qty_usd, privacyHidden)}</td>
                        <td className="px-3 py-2.5 text-right font-mono text-muted-foreground">
                          {trimTrailingZeros(t.commission, 4)} {t.commission_asset}
                        </td>
                        <td className="px-4 py-2.5 text-right">
                          <div className={`font-semibold ${pnlClass(t.realized_pnl_base)}`}>
                            {formatSignedMaskedMoney(t.realized_pnl_base, privacyHidden)}
                          </div>
                          <div className="text-[10.5px] text-muted-foreground">
                            ${formatSigned(t.realized_pnl_usd)}
                          </div>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )
        ) : (incomesPage?.items?.length ?? 0) === 0 ? (
          <div className="p-8">
            <EmptyState icon={ReceiptText} title="暂无资金费率与盈亏流水" description="点击「立即同步币安」将自动回溯最近 30 天合约流水。" compact />
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full min-w-[700px] text-left text-xs">
              <thead className="border-b border-border-strong bg-surface-subtle text-[11px] text-muted-foreground">
                <tr>
                  <th className="px-4 py-2.5 font-medium">时间</th>
                  <th className="px-3 py-2.5 font-medium">类型</th>
                  <th className="px-3 py-2.5 font-medium">合约</th>
                  <th className="px-3 py-2.5 text-right font-medium">原始金额</th>
                  <th className="px-4 py-2.5 text-right font-medium">折算 ({baseCurrency} / USD)</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-border tabular-nums">
                {(incomesPage?.items ?? []).map((inc) => {
                  const badge = formatIncomeType(inc.income_type);
                  return (
                    <tr key={inc.id} className="hover:bg-surface-hover">
                      <td className="px-4 py-2.5 font-mono text-[11px] text-muted-foreground">
                        {formatLocalMonthDayTime(inc.occurred_at)}
                      </td>
                      <td className="px-3 py-2.5"><span className={badge.cls}>{badge.label}</span></td>
                      <td className="px-3 py-2.5 font-mono font-medium text-foreground">{inc.symbol || "--"}</td>
                      <td className={`px-3 py-2.5 text-right font-mono ${pnlClass(inc.income)}`}>
                        {formatSigned(trimTrailingZeros(inc.income, 4))} {inc.asset}
                      </td>
                      <td className="px-4 py-2.5 text-right">
                        <div className={`font-semibold ${pnlClass(inc.income_base)}`}>
                          {formatSignedMaskedMoney(inc.income_base, privacyHidden)}
                        </div>
                        <div className="text-[10.5px] text-muted-foreground">
                          ${formatSignedMaskedMoney(inc.income_usd, privacyHidden)}
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}

        {total > 0 ? (
          <div className="flex items-center justify-between border-t border-border-strong px-4 py-2.5 text-xs text-muted-foreground tabular-nums">
            <span>共 {total} 条 · 第 {page} / {totalPages} 页</span>
            <div className="flex items-center gap-1.5">
              <button
                type="button"
                disabled={page <= 1}
                onClick={() => setPage((p) => Math.max(1, p - 1))}
                className="ol-tool-btn h-7 w-7 px-0 disabled:opacity-40"
                aria-label="上一页"
              >
                <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
              </button>
              <button
                type="button"
                disabled={page >= totalPages}
                onClick={() => setPage((p) => Math.min(totalPages, p + 1))}
                className="ol-tool-btn h-7 w-7 px-0 disabled:opacity-40"
                aria-label="下一页"
              >
                <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
              </button>
            </div>
          </div>
        ) : null}
      </div>
    </div>
  );
}
