"use client";
// 总览页顶部资产主横幅：区分实际已结算净资产与含基金盘中估算值，并并列昨日结算与今日实时盈亏。

import Link from "next/link";
import { ArrowUpRight, Briefcase, HelpCircle, ReceiptText, RefreshCw } from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { openQuickEntryModal } from "@/components/layout/app-shell";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import type { DashboardTodayResponse } from "@/lib/api/dashboard";
import {
  formatLocalClockTime,
  formatLocalDate,
  formatMaskedMoney,
  formatSignedMaskedMoney,
  isZeroAmount,
} from "@/lib/format";

interface TodayHeroBannerProps {
  data: DashboardTodayResponse;
  ccy: string;
  privacyHidden: boolean;
  refreshing: boolean;
  updatedAt?: Date | null;
  onRefresh: () => void;
}

export function TodayHeroBanner({
  data,
  ccy,
  privacyHidden,
  refreshing,
  updatedAt,
  onRefresh,
}: TodayHeroBannerProps) {
  const pendingCount = data.pending_nav_count ?? 0;
  const hasEstimated = Boolean(data.has_estimated);
  const estDelta = data.estimated_fund_delta ?? "0.00";
  const hasLiability = !isZeroAmount(data.liability_total);
  const updatedTimeStr = formatLocalClockTime(updatedAt, true);
  const todayLocalStr = formatLocalDate(new Date().toISOString());
  const settledLabel =
    data.latest_settled_date === todayLocalStr ? "今日已完整结算" : "昨日已完整结算";

  return (
    <SpotlightCard className="ol-hero-banner p-5 sm:p-6">
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-12 lg:items-stretch">
        <div className="flex flex-col justify-between gap-5 lg:col-span-7">
          <div>
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="flex flex-wrap items-center gap-2">
                <h1 className="text-[19px] font-bold tracking-[-0.02em] text-foreground">
                  净资产
                </h1>
                <span className="ol-badge font-mono">{ccy}</span>
                <Tooltip>
                  <TooltipTrigger asChild>
                    <button
                      type="button"
                      aria-label="净资产口径说明"
                      className="inline-flex h-5 w-5 items-center justify-center rounded-full text-muted-foreground transition-colors hover:bg-surface-subtle hover:text-foreground"
                    >
                      <HelpCircle className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                  </TooltipTrigger>
                  <TooltipContent>
                    净资产 = 账户资金 + 投资持仓（实际已结算口径）- 总负债；含今日基金估算值单独列示。
                  </TooltipContent>
                </Tooltip>
                {pendingCount > 0 ? (
                  <span className="ol-badge ol-badge-warn">
                    {pendingCount} 只 QDII 净值待公布
                  </span>
                ) : null}
              </div>
              {updatedTimeStr ? (
                <span className="font-mono text-[11px] text-muted-foreground tabular-nums">
                  更新于 {updatedTimeStr}
                </span>
              ) : null}
            </div>

            <div className="mt-2 text-[36px] font-bold leading-none tracking-[-0.03em] text-foreground sm:text-[42px]">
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
                  <span>{settledLabel} ({data.latest_settled_date ?? "--"})</span>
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
                  <span className="text-[11px] text-muted-foreground tabular-nums">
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
                  <span className="text-[11px] text-muted-foreground">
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
              <div className="flex items-center gap-1.5 text-[11px] text-muted-foreground">
                <span>总负债 ({ccy})</span>
                {hasLiability ? <span className="ol-badge ol-badge-warn">待还</span> : null}
              </div>
              <div className="mt-0.5 text-[15px] font-semibold text-foreground tabular-nums">
                {hasLiability && !privacyHidden ? "−" : ""}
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
              aria-label="刷新实时行情"
              className="ol-tool-btn"
            >
              <RefreshCw
                className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`}
                aria-hidden="true"
              />
              <span>{refreshing ? "刷新中..." : "刷新行情"}</span>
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
                    投资持仓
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
                <button
                  type="button"
                  onClick={() => openQuickEntryModal({ mode: "ledger" })}
                  className="cursor-pointer text-xs font-semibold text-accent-ink hover:underline"
                >
                  记一笔 →
                </button>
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
