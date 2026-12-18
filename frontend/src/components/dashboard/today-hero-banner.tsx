"use client";

import Link from "next/link";
import { ArrowUpRight, Briefcase, ReceiptText, RefreshCw } from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import type { DashboardTodayResponse } from "@/lib/api/dashboard";
import {
  formatMaskedMoney,
  formatSignedMaskedMoney,
  isZeroAmount,
} from "@/lib/format";

interface TodayHeroBannerProps {
  data: DashboardTodayResponse;
  ccy: string;
  privacyHidden: boolean;
  refreshing: boolean;
  onRefresh: () => void;
}

export function TodayHeroBanner({
  data,
  ccy,
  privacyHidden,
  refreshing,
  onRefresh,
}: TodayHeroBannerProps) {
  const pendingCount = data.pending_nav_count ?? 0;
  const hasEstimated = Boolean(data.has_estimated);
  const estDelta = data.estimated_fund_delta ?? "0.00";

  return (
    <SpotlightCard className="ol-hero-banner p-5 sm:p-6">
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-12 lg:items-stretch">
        <div className="flex flex-col justify-between gap-5 lg:col-span-7">
          <div>
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="flex flex-wrap items-center gap-2">
                <span className="ol-badge">
                  <span className="ol-pulse-beacon" aria-hidden="true" />
                  <span>全资产实时总览 · 主币种 {ccy}</span>
                </span>
                {hasEstimated ? (
                  <span className="ol-badge ol-badge-accent">实际不含估 · 含估值单列</span>
                ) : null}
                {pendingCount > 0 ? (
                  <span className="ol-badge ol-badge-warn">
                    {pendingCount} 只 QDII 净值待公布
                  </span>
                ) : null}
              </div>
              <button
                type="button"
                disabled={refreshing}
                onClick={onRefresh}
                aria-label="刷新总览数据"
                className="ol-tool-btn lg:hidden"
              >
                <RefreshCw
                  className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`}
                  aria-hidden="true"
                />
                <span>刷新</span>
              </button>
            </div>

            <h1 className="mt-3 text-[13px] font-medium text-muted-foreground">
              个人全资产工作台总览（净资产 = 账户资金 + 投资持仓 - 负债）
            </h1>

            <div className="mt-1.5 text-[34px] font-bold leading-none tracking-[-0.03em] text-foreground sm:text-[40px]">
              <RollingNumber value={data.net_worth} hidden={privacyHidden} animateOnMount />
            </div>
            {hasEstimated && data.estimated_net_worth ? (
              <div className="mt-1.5 flex flex-wrap items-center gap-2 text-[12px] text-muted-foreground tabular-nums">
                <span>
                  含今日估算{" "}
                  <strong className="font-semibold text-foreground">
                    {formatMaskedMoney(data.estimated_net_worth, privacyHidden)}
                  </strong>
                </span>
                {!isZeroAmount(estDelta) ? (
                  <span className={`font-medium ${pnlClass(estDelta)}`}>
                    (基金估 {formatSignedMaskedMoney(estDelta, privacyHidden)})
                  </span>
                ) : null}
              </div>
            ) : null}

            <div className="mt-4 grid grid-cols-1 gap-2.5 sm:grid-cols-2">
              <div className="rounded-[var(--radius)] border border-border bg-surface/80 px-3.5 py-2.5">
                <div className="flex items-center justify-between gap-2 text-[11px] text-muted-foreground">
                  <span>昨日已完整结算 ({data.latest_settled_date ?? "--"})</span>
                  {data.yesterday_settled_pct ? (
                    <span
                      className={`font-semibold tabular-nums ${pnlClass(data.yesterday_settled_pct)}`}
                    >
                      {formatSigned(data.yesterday_settled_pct)}%
                    </span>
                  ) : null}
                </div>
                <div className="mt-1 flex items-baseline justify-between gap-2">
                  <span
                    className={`text-[17px] font-bold tabular-nums ${pnlClass(data.yesterday_settled_pnl)}`}
                  >
                    {data.yesterday_settled_pnl !== null &&
                    data.yesterday_settled_pnl !== undefined ? (
                      <RollingNumber
                        value={data.yesterday_settled_pnl}
                        hidden={privacyHidden}
                        animateOnMount
                        signed
                      />
                    ) : (
                      "--"
                    )}
                  </span>
                  <span className="text-[10.5px] text-muted-foreground tabular-nums">
                    股 {formatSignedMaskedMoney(data.yesterday_stock_pnl ?? "0.00", privacyHidden)} ·
                    基 {formatSignedMaskedMoney(data.yesterday_fund_pnl ?? "0.00", privacyHidden)}
                  </span>
                </div>
              </div>

              <div className="rounded-[var(--radius)] border border-border bg-surface/80 px-3.5 py-2.5">
                <div className="flex items-center justify-between gap-2 text-[11px] text-muted-foreground">
                  <span>今日实时 / 盘中估算</span>
                  <Link
                    href="/trends"
                    className="inline-flex items-center gap-0.5 font-semibold text-accent-ink hover:underline"
                  >
                    <span>每日复盘</span>
                    <ArrowUpRight className="h-3 w-3" aria-hidden="true" />
                  </Link>
                </div>
                <div className="mt-1 flex items-baseline justify-between gap-2">
                  <span className={`text-[17px] font-bold tabular-nums ${pnlClass(data.today_live_pnl)}`}>
                    {data.today_live_pnl !== null && data.today_live_pnl !== undefined ? (
                      <RollingNumber
                        value={data.today_live_pnl}
                        hidden={privacyHidden}
                        animateOnMount
                        signed
                      />
                    ) : (
                      "--"
                    )}
                  </span>
                  <span className="text-[10.5px] text-muted-foreground">
                    {pendingCount > 0
                      ? "不含 T+1 待公布基金"
                      : data.has_estimated
                        ? "含 QDII 实时估算"
                        : "全市场已对齐"}
                  </span>
                </div>
              </div>
            </div>
          </div>

          <div className="ol-metric-well grid grid-cols-2 gap-3 px-4 py-3">
            <div>
              <div className="text-[11px] text-muted-foreground">
                总资产 · 实际 ({ccy})
              </div>
              <div className="mt-0.5 text-[15px] font-semibold text-foreground tabular-nums">
                <RollingNumber value={data.total_assets} hidden={privacyHidden} animateOnMount />
              </div>
              {hasEstimated && data.estimated_total_assets ? (
                <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                  含估算{" "}
                  <span className="font-medium text-foreground/85">
                    {formatMaskedMoney(data.estimated_total_assets, privacyHidden)}
                  </span>
                </div>
              ) : null}
            </div>
            <div>
              <div className="text-[11px] text-muted-foreground">总负债 ({ccy})</div>
              <div
                className={`mt-0.5 text-[15px] font-semibold tabular-nums ${
                  isZeroAmount(data.liability_total) ? "text-foreground" : "text-danger"
                }`}
              >
                <RollingNumber value={data.liability_total} hidden={privacyHidden} animateOnMount />
              </div>
            </div>
          </div>
        </div>

        <div className="flex flex-col justify-between gap-3 lg:col-span-5">
          <div className="hidden items-center justify-end gap-2 lg:flex">
            <button
              type="button"
              disabled={refreshing}
              onClick={onRefresh}
              aria-label="刷新总览数据"
              className="ol-tool-btn"
            >
              <RefreshCw
                className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`}
                aria-hidden="true"
              />
              <span>{refreshing ? "刷新中..." : "刷新数据"}</span>
            </button>
          </div>

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-1">
            <article className="ol-surface-card ol-surface-card-interactive p-4">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-2.5">
                  <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
                    <Briefcase className="h-4 w-4" />
                  </div>
                  <span className="text-[13px] font-semibold text-foreground">
                    投资持仓与现金
                  </span>
                </div>
                <Link
                  href="/investments"
                  className="text-xs font-semibold text-accent-ink hover:underline"
                >
                  看持仓 →
                </Link>
              </div>
              <div className="mt-2.5 flex items-baseline justify-between gap-3">
                <span className="text-[20px] font-bold tracking-[-0.02em] text-foreground tabular-nums">
                  <RollingNumber value={data.invest_total} hidden={privacyHidden} animateOnMount />
                </span>
                <span className="text-[11.5px] text-muted-foreground tabular-nums">
                  可用资金 {formatMaskedMoney(data.cash_total, privacyHidden)}
                </span>
              </div>
              {hasEstimated && data.estimated_invest_total ? (
                <div className="mt-1 flex items-center justify-between gap-2 text-[11px] text-muted-foreground tabular-nums">
                  <span>
                    含今日估算{" "}
                    <strong className="font-medium text-foreground/85">
                      {formatMaskedMoney(data.estimated_invest_total, privacyHidden)}
                    </strong>
                  </span>
                  {!isZeroAmount(estDelta) ? (
                    <span className={`font-medium ${pnlClass(estDelta)}`}>
                      {formatSignedMaskedMoney(estDelta, privacyHidden)}
                    </span>
                  ) : null}
                </div>
              ) : null}
            </article>

            <article className="ol-surface-card ol-surface-card-interactive p-4">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-2.5">
                  <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
                    <ReceiptText className="h-4 w-4" />
                  </div>
                  <span className="text-[13px] font-semibold text-foreground">今日日常收支</span>
                </div>
                <Link href="/ledger" className="text-xs font-semibold text-accent-ink hover:underline">
                  记一笔 →
                </Link>
              </div>
              <div className="mt-2.5 flex items-baseline justify-between gap-3">
                <span className="text-[20px] font-bold tracking-[-0.02em] text-foreground tabular-nums">
                  <RollingNumber value={data.today_expense} hidden={privacyHidden} animateOnMount />
                </span>
                <span className="text-[11.5px] text-muted-foreground tabular-nums">
                  今日收入 {formatMaskedMoney(data.today_income, privacyHidden)}
                </span>
              </div>
            </article>
          </div>
        </div>
      </div>
    </SpotlightCard>
  );
}
