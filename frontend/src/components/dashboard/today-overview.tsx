"use client";

import Link from "next/link";
import { useCallback, useEffect, useRef, useState } from "react";
import { ArrowUpRight, ReceiptText, TrendingUp } from "lucide-react";
import { AllocationDonut } from "@/components/dashboard/allocation-donut";
import { OverviewAccountsCard } from "@/components/dashboard/overview-accounts-card";
import { OverviewPulseStrip } from "@/components/dashboard/overview-pulse-strip";
import { OverviewTrendCard } from "@/components/dashboard/overview-trend-card";
import { TodayHeroBanner } from "@/components/dashboard/today-hero-banner";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { CategoryIcon } from "@/components/ui/category-icon";
import { EmptyState } from "@/components/ui/empty-state";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { toast } from "sonner";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError, isNetworkError } from "@/lib/api/client";
import { type DashboardTodayResponse, fetchDashboardToday } from "@/lib/api/dashboard";
import {
  formatGroupedDecimal,
  formatLocalMonthDayTime,
  formatMaskedMoney,
  formatSignedMaskedMoney,
} from "@/lib/format";
import {
  GLOBAL_REFRESH_EVENT,
  beginGlobalRefreshActivity,
  endGlobalRefreshActivity,
  reportMarketHealth,
  reportMarketHealthFromMeta,
} from "@/lib/market-status";
import { animateRefreshSettle, useGsapStagger } from "@/lib/motion";
import { useThemePrefs } from "@/lib/theme";

const TODAY_CACHE_KEY = "dashboard:today";

export function TodayOverview() {
  const { privacyHidden } = useThemePrefs();
  const [data, setData] = useState<DashboardTodayResponse | null>(() =>
    getCached<DashboardTodayResponse>(TODAY_CACHE_KEY),
  );
  const [loading, setLoading] = useState(
    () => !getCached<DashboardTodayResponse>(TODAY_CACHE_KEY),
  );
  const [refreshing, setRefreshing] = useState(false);
  const [updatedAt, setUpdatedAt] = useState<Date | null>(null);
  const [error, setError] = useState<string | null>(null);
  const stageRef = useRef<HTMLDivElement | null>(null);

  const load = useCallback(async (forceRefresh = false) => {
    const cached = getCached<DashboardTodayResponse>(TODAY_CACHE_KEY);
    if (cached && !forceRefresh) {
      setData(cached);
      setLoading(false);
    }
    if (forceRefresh) {
      setRefreshing(true);
      beginGlobalRefreshActivity();
    }
    setError(null);
    try {
      const res = await fetchDashboardToday(forceRefresh);
      const quoteTime = res.quotes_updated_at ? new Date(res.quotes_updated_at) : new Date();
      setData(res);
      setUpdatedAt(quoteTime);
      setCached(TODAY_CACHE_KEY, res);
      reportMarketHealthFromMeta(res);
      if (forceRefresh) {
        if (res.refresh_timed_out) toast.warning("部分行情源超时，已保留本地缓存");
        else toast.success("资产总览已刷新");
        animateRefreshSettle(stageRef.current);
      }
    } catch (err: unknown) {
      if (err instanceof ApiError && err.status === 401) return;
      if (isNetworkError(err)) {
        reportMarketHealth({ status: "offline", message: err.message });
        if (forceRefresh) toast.warning("网络暂不可达，当前展示本地缓存");
        if (cached) return;
      }
      const msg =
        err instanceof ApiError || isNetworkError(err) ? err.message : "加载资产总览失败";
      setError(msg);
      if (!isNetworkError(err)) {
        reportMarketHealth({ status: "error", message: msg });
      }
    } finally {
      setLoading(false);
      setRefreshing(false);
      if (forceRefresh) endGlobalRefreshActivity();
    }
  }, []);

  useEffect(() => {
    void load(false);
  }, [load]);

  useEffect(() => {
    const onDataChanged = () => void load(false);
    const onGlobalRefresh = () => void load(true);
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    window.addEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    return () => {
      window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
      window.removeEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    };
  }, [load]);

  useGsapStagger(stageRef, "[data-ov-section]", [Boolean(data)], {
    y: 16,
    duration: 0.46,
    stagger: 0.055,
  });

  const ccy = data?.base_currency ?? "CNY";
  const recentTxs = data?.recent_transactions ?? [];

  return (
    <main className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

      {loading ? (
        <section className="ol-hero-banner p-5 sm:p-6" aria-label="正在加载总览">
          <div className="grid grid-cols-1 gap-6 lg:grid-cols-12">
            <div className="space-y-4 lg:col-span-7">
              <div className="ol-shimmer-line h-5 w-44 rounded-[var(--radius-sm)]" />
              <div className="ol-shimmer-line h-11 w-56 rounded-[var(--radius-sm)]" />
              <div className="ol-shimmer-line h-16 w-full rounded-[var(--radius)]" />
            </div>
            <div className="space-y-3 lg:col-span-5">
              <div className="ol-shimmer-line ml-auto h-8 w-24 rounded-[var(--radius-sm)]" />
              <div className="ol-shimmer-line h-24 w-full rounded-[var(--radius)]" />
              <div className="ol-shimmer-line h-24 w-full rounded-[var(--radius)]" />
            </div>
          </div>
        </section>
      ) : data ? (
        <div
          ref={stageRef}
          className={`space-y-5 transition-opacity duration-200 ${refreshing ? "opacity-80" : "opacity-100"}`}
        >
          <div data-ov-section>
            <TodayHeroBanner
              data={data}
              ccy={ccy}
              privacyHidden={privacyHidden}
              refreshing={refreshing}
              updatedAt={updatedAt}
              onRefresh={() => void load(true)}
            />
          </div>

          <div data-ov-section>
            <OverviewPulseStrip
              data={data}
              baseCurrency={ccy}
              privacyHidden={privacyHidden}
            />
          </div>

          {/* Golden 7 : 5 Asymmetric Chart + Allocation Row */}
          <section data-ov-section className="grid grid-cols-1 gap-4 lg:grid-cols-12">
            <div className="lg:col-span-7">
              <OverviewTrendCard
                points={data.recent_points ?? []}
                baseCurrency={ccy}
                privacyHidden={privacyHidden}
              />
            </div>

            <div className="ol-surface-card flex flex-col p-5 lg:col-span-5">
              <div className="flex items-center justify-between">
                <h2 className="text-[15.5px] font-bold text-foreground">全资产大类占比</h2>
                <Link
                  href="/accounts"
                  className="inline-flex items-center gap-0.5 text-xs font-semibold text-accent-ink hover:underline"
                >
                  <span>账户明细</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </Link>
              </div>

              <AllocationDonut
                items={data.allocation ?? []}
                totalAssets={data.total_assets}
                liabilityTotal={data.liability_total}
                baseCurrency={ccy}
                privacyHidden={privacyHidden}
              />
            </div>
          </section>

          {/* Balanced 6 : 6 Holdings + Accounts Snapshot Row */}
          <section data-ov-section className="grid grid-cols-1 items-stretch gap-4 lg:grid-cols-12">
            <div className="ol-surface-card flex h-full flex-col p-5 lg:col-span-6">
              <div className="flex items-center justify-between">
                <h2 className="text-[15.5px] font-bold text-foreground">持仓异动 Top 5</h2>
                <Link
                  href="/investments"
                  className="inline-flex items-center gap-0.5 text-xs font-semibold text-accent-ink hover:underline"
                >
                  <span>全部持仓</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </Link>
              </div>

              {!data.top_movers || data.top_movers.length === 0 ? (
                <div className="mt-4">
                  <EmptyState
                    icon={TrendingUp}
                    title="暂无活跃持仓"
                    description="录入股票、公募基金、QDII 或加密货币持仓后，将在此追踪异动排名。"
                    action={
                      <Link href="/investments" className="ol-tool-btn-primary">
                        前往录入持仓
                      </Link>
                    }
                    compact
                  />
                </div>
              ) : (
                <div className="mt-3 divide-y divide-border">
                  {data.top_movers.map((m) => {
                    const isPending = m.live_status === "pending_nav";
                    const isClosed = m.live_status === "closed";
                    const isClosedWait =
                      isClosed && (m.live_pnl_base === null || m.live_pnl_base === undefined);
                    const useYesterday = isPending || isClosedWait;
                    const displayPnl = useYesterday
                      ? m.yesterday_pnl_base
                      : (m.live_pnl_base ?? m.today_pnl_base);
                    const displayPct = useYesterday ? m.yesterday_change_pct : m.change_pct;
                    return (
                      <div
                        key={`${m.asset_id}-${m.symbol}`}
                        className="flex items-center justify-between gap-3 py-3 text-xs"
                      >
                        <div className="min-w-0">
                          <div className="flex flex-wrap items-center gap-1.5">
                            <span className="truncate text-[13.5px] font-semibold text-foreground">
                              {m.name}
                            </span>
                            <QdiiEstimateBadge
                              isEstimated={m.is_estimated}
                              valuationDetail={m.valuation_detail}
                            />
                            {isPending ? (
                              <span className="ol-badge ol-badge-warn">
                                {m.price_date ? `${String(m.price_date).slice(5)} 净值` : "待公布"}
                              </span>
                            ) : isClosed ? (
                              <span className="ol-badge">
                                {m.price_date ? `${String(m.price_date).slice(5)} 收盘` : "待开盘"}
                              </span>
                            ) : null}
                          </div>
                          <div className="mt-0.5 font-mono text-[11.5px] text-muted-foreground tabular-nums">
                            {m.symbol} · 现价{" "}
                            {formatGroupedDecimal(trimTrailingZeros(m.latest_price, 2))}
                          </div>
                        </div>
                        <div className="shrink-0 text-right">
                          <div
                            className={`text-[13.5px] font-semibold tabular-nums ${pnlClass(displayPnl)}`}
                          >
                            {displayPnl !== null && displayPnl !== undefined
                              ? formatSignedMaskedMoney(displayPnl, privacyHidden)
                              : "--"}
                          </div>
                          <div className={`mt-0.5 text-[11.5px] tabular-nums ${pnlClass(displayPct)}`}>
                            {displayPct ? `${formatSigned(displayPct)}%` : "--"}
                          </div>
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </div>

            <div className="h-full lg:col-span-6">
              <OverviewAccountsCard
                accounts={data.account_snapshots ?? []}
                cashTotal={data.cash_total}
                investTotal={data.invest_total}
                liabilityTotal={data.liability_total}
                baseCurrency={ccy}
                privacyHidden={privacyHidden}
              />
            </div>
          </section>

          {/* Recent 10 Expense Transactions Feed */}
          <section data-ov-section className="ol-surface-card p-5">
            <div className="flex items-center justify-between">
              <h2 className="text-[15.5px] font-bold text-foreground">近期日常收支</h2>
              <Link
                href="/ledger"
                className="inline-flex items-center gap-0.5 text-xs font-semibold text-accent-ink hover:underline"
              >
                <span>前往记账</span>
                <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
              </Link>
            </div>
            {recentTxs.length === 0 ? (
              <div className="mt-4">
                <EmptyState
                  icon={ReceiptText}
                  title="近期暂无收支流水"
                  description="点击顶栏「记一笔」或按快捷键 ⌘J，3 秒完成日常消费录入。"
                  compact
                />
              </div>
            ) : (
              <div className="mt-3 divide-y divide-border">
                {recentTxs.map((tx) => {
                  const isInc = tx.tx_type === "income";
                  const isTransfer = tx.tx_type === "transfer";
                  return (
                    <div key={tx.id} className="flex items-center justify-between gap-3 py-2.5 text-xs">
                      <div className="flex min-w-0 items-center gap-2.5">
                        <span className="grid h-7 w-7 shrink-0 place-items-center rounded-[var(--radius-sm)] border border-border bg-surface-subtle text-accent-ink">
                          <CategoryIcon icon={tx.category_icon} className="h-3.5 w-3.5" />
                        </span>
                        <div className="min-w-0">
                          <div className="truncate text-[13px] font-medium text-foreground">
                            {tx.category_name ?? (isTransfer ? "账户转账" : "未分类")}
                            {tx.note ? (
                              <span className="ml-2 font-normal text-muted-foreground">
                                {tx.note}
                              </span>
                            ) : null}
                          </div>
                          <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                            {tx.account_name} · {formatLocalMonthDayTime(tx.occurred_at)}
                          </div>
                        </div>
                      </div>
                      <div
                        className={`shrink-0 text-[13px] font-semibold tabular-nums ${
                          isInc ? "text-income" : "text-foreground"
                        }`}
                      >
                        {isInc ? "+" : isTransfer ? "" : "-"}
                        {formatMaskedMoney(tx.amount, privacyHidden)} {tx.currency}
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </section>
        </div>
      ) : null}
    </main>
  );
}
