"use client";
// 币安统一账户与 UM/CM 合约持仓总览面板：支持多连接切换、抵押借币折叠及下钻历史买卖/资金流水。

import Link from "next/link";
import { useState } from "react";
import {
  Activity,
  ChevronDown,
  ChevronUp,
  Coins,
  Link2,
  RefreshCw,
  ShieldCheck,
  TrendingUp,
} from "lucide-react";
import { FuturesHistoryPanel } from "@/components/investments/futures-history-panel";
import { FuturesPositionDrawer } from "@/components/investments/futures-position-drawer";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import { EmptyState } from "@/components/ui/empty-state";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import type { ExchangeFuturesOverviewResponse, FuturesPositionOut } from "@/lib/api/exchanges";
import { isPositiveDecimal } from "@/lib/decimal";
import {
  formatLocalMonthDayTime,
  formatMaskedMoney,
  formatSignedMaskedMoney,
} from "@/lib/format";

interface FuturesPositionsPanelProps {
  data: ExchangeFuturesOverviewResponse | null;
  privacyHidden: boolean;
  syncing: boolean;
  onSyncAll: () => void;
}

// 按保证金状态返回风险徽标样式（NORMAL 安全，追保/补保证金预警，其余按高风险处理）
function statusBadgeClass(status?: string | null): string {
  if (!status || status === "NORMAL") return "ol-badge ol-badge-ok";
  if (status === "MARGIN_CALL" || status === "SUPPLY_MARGIN") return "ol-badge ol-badge-warn";
  return "ol-badge border-danger-border bg-danger-soft text-danger";
}

export function FuturesPositionsPanel({
  data,
  privacyHidden,
  syncing,
  onSyncAll,
}: FuturesPositionsPanelProps) {
  const [subTab, setSubTab] = useState<"positions" | "trades" | "incomes">("positions");
  const [selectedPos, setSelectedPos] = useState<FuturesPositionOut | null>(null);
  const [showCollaterals, setShowCollaterals] = useState(true);
  const [selectedConnId, setSelectedConnId] = useState<string>("all");

  if (!data || data.connections_count === 0) {
    return (
      <div className="ol-surface-card p-8">
        <EmptyState
          icon={Link2}
          title="尚未绑定币安统一账户 / 合约连接"
          description="前往系统设置绑定只读 API Key 后，即可在此查看统一账户净权益、uniMMR 风险率、抵押借币与 UM/CM 多空仓位明细。"
          action={
            <Link href="/settings#sec-exchanges" className="ol-tool-btn-primary">
              前往设置绑定币安
            </Link>
          }
        />
      </div>
    );
  }

  const baseCcy = data.base_currency;
  const connections = data.connections ?? [];
  const allPositions = data.positions ?? [];
  const allCollaterals = data.collateral_balances ?? [];
  const visiblePositions =
    selectedConnId === "all"
      ? allPositions
      : allPositions.filter((p) => p.connection_id === selectedConnId);
  const visibleCollaterals =
    selectedConnId === "all"
      ? allCollaterals
      : allCollaterals.filter((c) => c.connection_id === selectedConnId);
  const primaryConn =
    selectedConnId === "all"
      ? connections[0]
      : connections.find((c) => c.id === selectedConnId) ?? connections[0];

  return (
    <div className="space-y-4">
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <SpotlightCard className="p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge h-8 w-8" aria-hidden="true">
              <Coins className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">
              统一账户 / 合约净权益 ({baseCcy})
            </span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
            <RollingNumber
              value={data.total_actual_equity_base}
              hidden={privacyHidden}
              animateOnMount
            />
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            ≈ ${formatMaskedMoney(data.total_actual_equity_usd, privacyHidden)} USD
          </div>
        </SpotlightCard>

        <SpotlightCard className="p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
              <TrendingUp className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">当前未实现盈亏</span>
          </div>
          <div
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] ${pnlClass(data.total_unrealized_base)}`}
          >
            <RollingNumber
              value={data.total_unrealized_base}
              hidden={privacyHidden}
              animateOnMount
              signed
            />
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            ≈ {formatSignedMaskedMoney(data.total_unrealized_usd, privacyHidden)} USD · {data.total_open_positions} 笔开仓
          </div>
        </SpotlightCard>

        <SpotlightCard className="p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
              <Activity className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">当日合约盈亏</span>
          </div>
          <div
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] ${pnlClass(data.total_today_pnl_base)}`}
          >
            <RollingNumber
              value={data.total_today_pnl_base}
              hidden={privacyHidden}
              animateOnMount
              signed
            />
          </div>
          <div className="mt-1.5 text-[11px] leading-snug text-muted-foreground tabular-nums">
            24h 已实现 {formatSignedMaskedMoney(data.total_realized_24h_usd, privacyHidden)} ·
            资金费 {formatSignedMaskedMoney(data.total_funding_24h_usd, privacyHidden)} ·
            手续费 {formatSignedMaskedMoney(data.total_commission_24h_usd, privacyHidden)}
          </div>
        </SpotlightCard>

        <SpotlightCard className="p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2.5">
              <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
                <ShieldCheck className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">保证金风险度</span>
            </div>
            <span className={statusBadgeClass(primaryConn?.account_status)}>
              {primaryConn?.account_status ?? "NORMAL"}
            </span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {primaryConn?.uni_mmr ? `${trimTrailingZeros(primaryConn.uni_mmr, 2)}` : "--"}
            {primaryConn?.uni_mmr ? (
              <span className="ml-1 text-xs font-normal text-muted-foreground">uniMMR</span>
            ) : null}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            {primaryConn?.last_synced_at
              ? `同步于 ${formatLocalMonthDayTime(primaryConn.last_synced_at)}`
              : "尚未完成同步"}
          </div>
        </SpotlightCard>
      </div>

      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex flex-wrap items-center gap-1.5">
          {connections.length > 1 ? (
            <button
              type="button"
              onClick={() => setSelectedConnId("all")}
              className={`ol-tool-btn h-8 px-3 text-xs ${selectedConnId === "all" ? "border-accent-border bg-accent-soft text-accent-ink" : ""}`}
            >
              全部连接 ({connections.length})
            </button>
          ) : null}
          {connections.map((c) => (
            <button
              key={c.id}
              type="button"
              onClick={() => setSelectedConnId(c.id)}
              className={`ol-tool-btn h-8 px-3 text-xs ${selectedConnId === c.id ? "border-accent-border bg-accent-soft text-accent-ink" : ""}`}
            >
              {c.label}
              <span className="ml-1 text-[10px] text-muted-foreground">
                {c.account_mode === "portfolio_margin" ? "PM" : "经典"}
              </span>
            </button>
          ))}
        </div>
        <div className="flex items-center gap-2">
          <button
            type="button"
            disabled={syncing}
            onClick={onSyncAll}
            className="ol-tool-btn h-8 px-3 text-xs"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${syncing ? "animate-spin" : ""}`} aria-hidden="true" />
            <span>立即同步币安</span>
          </button>
          <Link href="/settings#sec-exchanges" className="ol-tool-btn h-8 px-3 text-xs">
            管理连接
          </Link>
        </div>
      </div>

      <SegmentedControl
        ariaLabel="切换合约持仓与历史记录视图"
        value={subTab}
        onChange={setSubTab}
        options={[
          { value: "positions", label: "当前持仓", count: visiblePositions.length },
          { value: "trades", label: "买卖成交历史" },
          { value: "incomes", label: "资金费率与盈亏" },
        ]}
      />

      {subTab !== "positions" ? (
        <FuturesHistoryPanel
          mode={subTab}
          connectionId={selectedConnId === "all" ? undefined : selectedConnId}
          baseCurrency={baseCcy}
          privacyHidden={privacyHidden}
        />
      ) : (
      <>
      <div className="ol-surface-card overflow-hidden">
        <div className="flex items-center justify-between border-b border-border-strong px-5 py-3.5">
          <h3 className="text-sm font-bold text-foreground">
            合约开仓明细（点击行查看完整保证金与成交历史）
          </h3>
          <span className="text-xs text-muted-foreground tabular-nums">
            共 {visiblePositions.length} 笔
          </span>
        </div>
        {visiblePositions.length === 0 ? (
          <div className="p-8 text-center text-xs text-muted-foreground">
            当前无开仓合约头寸
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full min-w-[920px] text-left text-xs">
              <thead className="border-b border-border-strong bg-surface-subtle text-[11px] text-muted-foreground">
                <tr>
                  <th className="px-4 py-2.5 font-medium">合约 / 类型</th>
                  <th className="px-3 py-2.5 font-medium">方向 / 杠杆</th>
                  <th className="px-3 py-2.5 text-right font-medium">持仓 / 名义 / 挂单</th>
                  <th className="px-3 py-2.5 text-right font-medium">保证金 / ROE</th>
                  <th className="px-3 py-2.5 text-right font-medium">开仓 / 标记 / 平衡价</th>
                  <th className="px-3 py-2.5 text-right font-medium">强平参考</th>
                  <th className="px-4 py-2.5 text-right font-medium">未实现盈亏</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-border tabular-nums">
                {visiblePositions.map((p) => {
                  const isLong = p.position_side === "LONG";
                  const connMode = connections.find((c) => c.id === p.connection_id)?.account_mode;
                  const orderNotional =
                    isPositiveDecimal(p.bid_notional_usd) || isPositiveDecimal(p.ask_notional_usd);
                  return (
                    <tr
                      key={p.id}
                      onClick={() => setSelectedPos(p)}
                      className="cursor-pointer transition-colors hover:bg-surface-hover"
                    >
                      <td className="px-4 py-3">
                        <div className="flex items-center gap-2">
                          <span className="font-mono text-[13px] font-bold text-foreground">
                            {p.symbol}
                          </span>
                          <span className="ol-badge py-0 text-[10px]">
                            {p.market_type === "UM" ? "U本位" : "币本位"}
                          </span>
                        </div>
                        <div className="mt-0.5 text-[11px] text-muted-foreground">
                          {p.connection_label} · {p.margin_asset}
                        </div>
                      </td>
                      <td className="px-3 py-3">
                        <span
                          className={`ol-badge py-0 text-[11px] font-semibold ${
                            isLong ? "text-pnl-up" : "text-pnl-down"
                          }`}
                        >
                          {isLong ? "做多" : "做空"} {p.leverage}x
                        </span>
                        <div className="mt-0.5 text-[11px] text-muted-foreground">
                          {p.margin_type === "isolated" ? "逐仓" : "全仓"}
                        </div>
                      </td>
                      <td className="px-3 py-3 text-right font-mono">
                        <div className="text-foreground">{trimTrailingZeros(p.position_amt, 2)}</div>
                        <div className="text-[11px] text-muted-foreground">
                          ${formatMaskedMoney(p.notional_usd, privacyHidden)}
                          {orderNotional ? ` · 挂 ${trimTrailingZeros(p.ask_notional_usd ?? "0", 0)}/${trimTrailingZeros(p.bid_notional_usd ?? "0", 0)}` : ""}
                        </div>
                      </td>
                      <td className="px-3 py-3 text-right font-mono">
                        <div className="text-foreground">
                          ${formatMaskedMoney(p.initial_margin_usd ?? "0.00", privacyHidden)}
                        </div>
                        <div className={`text-[11px] font-semibold ${pnlClass(p.roe_pct)}`}>
                          {p.roe_pct ? `${formatSigned(p.roe_pct)}%` : "--"}
                        </div>
                      </td>
                      <td className="px-3 py-3 text-right font-mono">
                        <div className="text-foreground">
                          {trimTrailingZeros(p.mark_price, 2)}
                          <span className="ml-1 text-[10.5px] text-muted-foreground">
                            均 {trimTrailingZeros(p.entry_price, 2)}
                          </span>
                        </div>
                        <div className="text-[10.5px] text-muted-foreground">
                          平 {p.break_even_price ? trimTrailingZeros(p.break_even_price, 2) : "--"}
                        </div>
                      </td>
                      <td className="px-3 py-3 text-right">
                        {p.liquidation_price ? (
                          <span className="font-mono text-warning">
                            {trimTrailingZeros(p.liquidation_price, 2)}
                          </span>
                        ) : connMode === "portfolio_margin" ? (
                          <span className="ol-badge py-0 text-[10px]">统一保证金</span>
                        ) : (
                          <span className="text-muted-foreground">--</span>
                        )}
                      </td>
                      <td className="px-4 py-3 text-right">
                        <div className={`font-semibold ${pnlClass(p.unrealized_pnl_base)}`}>
                          {formatSignedMaskedMoney(p.unrealized_pnl_base, privacyHidden)}
                        </div>
                        <div className="text-[11px] text-muted-foreground">
                          ${formatSignedMaskedMoney(p.unrealized_pnl_usd, privacyHidden)}
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {visibleCollaterals.length > 0 ? (
        <div className="ol-surface-card overflow-hidden">
          <button
            type="button"
            onClick={() => setShowCollaterals((v) => !v)}
            className="flex w-full items-center justify-between border-b border-border-strong px-5 py-3.5 text-left"
          >
            <h3 className="text-sm font-bold text-foreground">
              统一账户抵押资产与借币明细（{visibleCollaterals.length} 项）
            </h3>
            {showCollaterals ? (
              <ChevronUp className="h-4 w-4 text-muted-foreground" />
            ) : (
              <ChevronDown className="h-4 w-4 text-muted-foreground" />
            )}
          </button>
          {showCollaterals ? (
            <div className="overflow-x-auto">
              <table className="w-full min-w-[740px] text-left text-xs">
                <thead className="border-b border-border-strong bg-surface-subtle text-[11px] text-muted-foreground">
                  <tr>
                    <th className="px-4 py-2.5 font-medium">币种</th>
                    <th className="px-3 py-2.5 text-right font-medium">总钱包余额</th>
                    <th className="px-3 py-2.5 text-right font-medium">全仓资产</th>
                    <th className="px-3 py-2.5 text-right font-medium">借币 / 利息</th>
                    <th className="px-3 py-2.5 text-right font-medium">UM 钱包 / 未实现</th>
                    <th className="px-4 py-2.5 text-right font-medium">CM 钱包 / 负余额</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-border font-mono tabular-nums">
                  {visibleCollaterals.map((c) => {
                    const hasDebt =
                      isPositiveDecimal(c.cross_margin_borrowed) ||
                      isPositiveDecimal(c.cross_margin_interest);
                    return (
                      <tr key={`${c.connection_id}-${c.asset}`} className="hover:bg-surface-hover">
                        <td className="px-4 py-2.5 font-sans font-semibold text-foreground">
                          {c.asset}
                        </td>
                        <td className="px-3 py-2.5 text-right text-foreground">
                          {trimTrailingZeros(c.total_wallet_balance, 4)}
                        </td>
                        <td className="px-3 py-2.5 text-right text-muted-foreground">
                          {trimTrailingZeros(c.cross_margin_asset, 4)}
                        </td>
                        <td className={`px-3 py-2.5 text-right ${hasDebt ? "font-semibold text-danger" : "text-muted-foreground"}`}>
                          {trimTrailingZeros(c.cross_margin_borrowed, 4)} /{" "}
                          {trimTrailingZeros(c.cross_margin_interest, 4)}
                        </td>
                        <td className="px-3 py-2.5 text-right text-muted-foreground">
                          {trimTrailingZeros(c.um_wallet_balance, 4)} /{" "}
                          <span className={pnlClass(c.um_unrealized_pnl)}>
                            {trimTrailingZeros(c.um_unrealized_pnl, 2)}
                          </span>
                        </td>
                        <td className="px-4 py-2.5 text-right text-muted-foreground">
                          {trimTrailingZeros(c.cm_wallet_balance, 4)} /{" "}
                          {trimTrailingZeros(c.negative_balance, 4)}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          ) : null}
        </div>
      ) : null}
      </>
      )}

      <FuturesPositionDrawer
        position={selectedPos}
        isPortfolioMargin={
          connections.find((c) => c.id === selectedPos?.connection_id)?.account_mode ===
          "portfolio_margin"
        }
        baseCurrency={baseCcy}
        privacyHidden={privacyHidden}
        onClose={() => setSelectedPos(null)}
      />
    </div>
  );
}
