"use client";
// 单合约持仓全维度详情抽屉：通过 Portal 挂载避免模糊闪烁，展示保证金/盈亏平衡价及该品种历史流水。

import { useEffect, useState } from "react";
import { createPortal } from "react-dom";
import { X } from "lucide-react";
import { formatFuturesAction, formatIncomeType } from "@/components/investments/futures-format";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import { SegmentedControl } from "@/components/ui/segmented-control";
import {
  type FuturesIncomeOut,
  type FuturesPositionOut,
  type FuturesTradeOut,
  fetchFuturesIncomes,
  fetchFuturesTrades,
} from "@/lib/api/exchanges";
import {
  formatLocalMonthDayTime,
  formatMaskedMoney,
  formatSignedMaskedMoney,
} from "@/lib/format";

interface FuturesPositionDrawerProps {
  position: FuturesPositionOut | null;
  isPortfolioMargin: boolean;
  baseCurrency: string;
  privacyHidden: boolean;
  onClose: () => void;
}

export function FuturesPositionDrawer({
  position,
  isPortfolioMargin,
  baseCurrency,
  privacyHidden,
  onClose,
}: FuturesPositionDrawerProps) {
  const [tab, setTab] = useState<"trades" | "incomes">("trades");
  const [trades, setTrades] = useState<FuturesTradeOut[]>([]);
  const [incomes, setIncomes] = useState<FuturesIncomeOut[]>([]);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!position) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [position, onClose]);

  useEffect(() => {
    if (!position) return;
    // 用 cancelled 标记防止快速切换合约时，早发慢到的请求覆盖当前选中品种数据
    let cancelled = false;
    setLoading(true);
    Promise.all([
      fetchFuturesTrades({ connectionId: position.connection_id, symbol: position.symbol, pageSize: 30 }).catch(() => null),
      fetchFuturesIncomes({ connectionId: position.connection_id, symbol: position.symbol, pageSize: 30 }).catch(() => null),
    ]).then(([tRes, iRes]) => {
      if (cancelled) return;
      setTrades(tRes?.items ?? []);
      setIncomes(iRes?.items ?? []);
      setLoading(false);
    });
    return () => { cancelled = true; };
  }, [position]);

  if (!position || typeof document === "undefined") return null;

  const isLong = position.position_side === "LONG";
  const metrics = [
    { label: "占用保证金 (USD)", value: `$${formatMaskedMoney(position.initial_margin_usd ?? "0.00", privacyHidden)}` },
    { label: "维持保证金 (USD)", value: `$${formatMaskedMoney(position.maint_margin_usd ?? "0.00", privacyHidden)}` },
    { label: "未实现盈亏 ROE", value: position.roe_pct ? `${formatSigned(position.roe_pct)}%` : "--", cls: pnlClass(position.roe_pct) },
    { label: "名义价值 (USD)", value: `$${formatMaskedMoney(position.notional_usd, privacyHidden)}` },
    { label: "开仓均价", value: trimTrailingZeros(position.entry_price, 2) },
    { label: "标记价格", value: trimTrailingZeros(position.mark_price, 2) },
    { label: "盈亏平衡价", value: position.break_even_price ? trimTrailingZeros(position.break_even_price, 2) : "--" },
    { label: "强平参考", value: position.liquidation_price ? trimTrailingZeros(position.liquidation_price, 2) : (isPortfolioMargin ? "统一保证金" : "--") },
    { label: "委买挂单名义 (USD)", value: `$${formatMaskedMoney(position.bid_notional_usd ?? "0.00", privacyHidden)}` },
    { label: "委卖挂单名义 (USD)", value: `$${formatMaskedMoney(position.ask_notional_usd ?? "0.00", privacyHidden)}` },
    { label: "挂单占用保证金", value: `$${formatMaskedMoney(position.open_order_initial_margin_usd ?? "0.00", privacyHidden)}` },
    { label: "仓位更新时间", value: formatLocalMonthDayTime(position.position_updated_at ?? position.updated_at) },
  ];

  // 通过 createPortal 挂载至 document.body，隔离父级毛玻璃与 overflow 上下文，防止全屏闪烁
  return createPortal(
    <div
      className="ol-drawer-scrim fixed inset-0 z-50 flex justify-end"
      role="dialog"
      aria-modal="true"
      aria-label={`${position.symbol} 合约详情`}
      onClick={onClose}
    >
      <div
        className="ol-drawer-panel flex h-full w-full max-w-xl flex-col border-l border-border-strong text-foreground"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-3 border-b border-border px-5 py-4">
          <div className="space-y-1">
            <div className="flex flex-wrap items-center gap-2">
              <h2 className="font-mono text-base font-bold">{position.symbol}</h2>
              <span className="ol-badge py-0 text-[10px]">{position.market_type === "UM" ? "U本位" : "币本位"}</span>
              <span className={`ol-badge py-0 text-[10px] font-semibold ${isLong ? "text-pnl-up" : "text-pnl-down"}`}>
                {isLong ? "做多" : "做空"} {position.leverage}x · {position.margin_type === "isolated" ? "逐仓" : "全仓"}
              </span>
            </div>
            <div className="text-xs text-muted-foreground tabular-nums">
              {position.connection_label} · 持仓量 {trimTrailingZeros(position.position_amt, 2)} · 浮盈{" "}
              <span className={`font-semibold ${pnlClass(position.unrealized_pnl_base)}`}>
                {formatSignedMaskedMoney(position.unrealized_pnl_base, privacyHidden)} {baseCurrency}
              </span>{" "}
              (${formatSignedMaskedMoney(position.unrealized_pnl_usd, privacyHidden)})
            </div>
          </div>
          <button type="button" onClick={onClose} aria-label="关闭合约详情抽屉" className="ol-tool-btn w-[34px] px-0">
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <div className="flex-1 space-y-4 overflow-y-auto px-5 py-4">
          <div className="grid grid-cols-2 gap-2.5 sm:grid-cols-3">
            {metrics.map((m) => (
              <div key={m.label} className="ol-metric-well px-3 py-2">
                <div className="text-[10.5px] text-muted-foreground">{m.label}</div>
                <div className={`mt-0.5 font-mono text-xs font-semibold tabular-nums ${m.cls ?? "text-foreground"}`}>
                  {m.value}
                </div>
              </div>
            ))}
          </div>

          <SegmentedControl
            ariaLabel="切换该合约历史记录"
            value={tab}
            onChange={setTab}
            options={[
              { value: "trades", label: "买卖成交历史", count: trades.length },
              { value: "incomes", label: "资金费与盈亏", count: incomes.length },
            ]}
          />

          {loading ? (
            <div className="py-8 text-center text-xs text-muted-foreground">正在加载该品种历史...</div>
          ) : tab === "trades" ? (
            trades.length === 0 ? (
              <div className="py-6 text-center text-xs text-muted-foreground">暂无该品种成交记录</div>
            ) : (
              <div className="divide-y divide-border text-xs tabular-nums">
                {trades.map((t) => {
                  const act = formatFuturesAction(t.side, t.position_side);
                  return (
                    <div key={t.id} className="flex items-center justify-between gap-2 py-2.5">
                      <div className="min-w-0">
                        <div className="flex items-center gap-1.5">
                          <span className={`ol-badge py-0 text-[10px] font-semibold ${act.isLongBias ? "text-pnl-up" : "text-pnl-down"}`}>
                            {act.label}
                          </span>
                          <span className="font-mono text-foreground">
                            {trimTrailingZeros(t.qty, 2)} @ {trimTrailingZeros(t.price, 2)}
                          </span>
                        </div>
                        <div className="mt-0.5 text-[10.5px] text-muted-foreground">
                          {formatLocalMonthDayTime(t.traded_at)} · 手续费 {trimTrailingZeros(t.commission, 4)} {t.commission_asset}
                        </div>
                      </div>
                      <div className="shrink-0 text-right">
                        <div className={`font-semibold ${pnlClass(t.realized_pnl_usd)}`}>
                          ${formatSignedMaskedMoney(t.realized_pnl_usd, privacyHidden)}
                        </div>
                        <div className="text-[10.5px] text-muted-foreground">
                          额 ${formatMaskedMoney(t.quote_qty_usd, privacyHidden)}
                        </div>
                      </div>
                    </div>
                  );
                })}
              </div>
            )
          ) : incomes.length === 0 ? (
            <div className="py-6 text-center text-xs text-muted-foreground">暂无该品种资金费或盈亏流水</div>
          ) : (
            <div className="divide-y divide-border text-xs tabular-nums">
              {incomes.map((inc) => {
                const b = formatIncomeType(inc.income_type);
                return (
                  <div key={inc.id} className="flex items-center justify-between gap-2 py-2.5">
                    <div>
                      <span className={b.cls}>{b.label}</span>
                      <div className="mt-0.5 text-[10.5px] text-muted-foreground">
                        {formatLocalMonthDayTime(inc.occurred_at)}
                      </div>
                    </div>
                    <div className="text-right font-mono">
                      <div className={`font-semibold ${pnlClass(inc.income_usd)}`}>
                        ${formatSignedMaskedMoney(inc.income_usd, privacyHidden)}
                      </div>
                      <div className="text-[10.5px] text-muted-foreground">
                        {formatSigned(trimTrailingZeros(inc.income, 4))} {inc.asset}
                      </div>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      </div>
    </div>,
    document.body,
  );
}
