"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import { ArrowUpRight, Briefcase, ReceiptText, RefreshCw, TrendingUp } from "lucide-react";
import { AllocationDonut } from "@/components/dashboard/allocation-donut";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { EmptyState } from "@/components/ui/empty-state";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError } from "@/lib/api/client";
import { type DashboardTodayResponse, fetchDashboardToday } from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatMaskedMoney, isZeroAmount } from "@/lib/format";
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
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async (forceRefresh = false) => {
    if (forceRefresh) setRefreshing(true);
    setError(null);
    try {
      const res = await fetchDashboardToday(forceRefresh);
      setData(res);
      setCached(TODAY_CACHE_KEY, res);
    } catch (err: unknown) {
      if (err instanceof ApiError && err.status === 401) {
        return;
      }
      setError(err instanceof ApiError ? err.message : "加载今日总览失败");
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }, []);

  useEffect(() => {
    void load(false);
  }, [load]);

  useEffect(() => {
    const onDataChanged = () => void load(false);
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    return () => window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
  }, [load]);

  const ccy = data?.base_currency ?? "CNY";

  return (
    <main className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

      {loading ? (
        <section className="ol-hero-banner p-5 sm:p-6" aria-label="正在加载今日总览">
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
        <>
          {/* Signature Wealth Hero Banner */}
          <SpotlightCard className="ol-hero-banner p-5 sm:p-6">
            <div className="grid grid-cols-1 gap-6 lg:grid-cols-12 lg:items-stretch">
              {/* Left Zone: Primary Net Worth + Today PnL + Assets/Liabilities */}
              <div className="flex flex-col justify-between gap-5 lg:col-span-7">
                <div>
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <div className="flex flex-wrap items-center gap-2">
                      <span className="ol-badge">
                        <span className="ol-pulse-beacon" aria-hidden="true" />
                        <span>实时净资产 · 主币种 {ccy}</span>
                      </span>
                      {data.has_estimated ? (
                        <span className="ol-badge ol-badge-accent">含 QDII 盘中估</span>
                      ) : null}
                    </div>
                    <button
                      type="button"
                      disabled={refreshing}
                      onClick={() => void load(true)}
                      aria-label="刷新今日总览"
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
                    个人全资产工作台总览
                  </h1>

                  <div className="mt-1.5 text-[34px] font-bold leading-none tracking-[-0.03em] text-foreground sm:text-[40px]">
                    <RollingNumber value={data.net_worth} hidden={privacyHidden} />
                  </div>

                  <div className="mt-3.5 flex flex-wrap items-center gap-2.5 text-sm">
                    <span className="text-xs text-muted-foreground">今日组合盈亏</span>
                    <span className={`font-bold tabular-nums ${pnlClass(data.today_pnl)}`}>
                      <RollingNumber
                        value={formatSigned(data.today_pnl)}
                        hidden={privacyHidden}
                      />
                    </span>
                    <span
                      className={`rounded-full border border-border bg-surface/80 px-2 py-0.5 text-[11px] font-semibold tabular-nums ${pnlClass(data.today_pnl_pct)}`}
                    >
                      {data.today_pnl_pct ? `${formatSigned(data.today_pnl_pct)}%` : "--"}
                    </span>
                    <Link
                      href="/trends"
                      className="inline-flex items-center gap-0.5 text-xs font-semibold text-accent-ink hover:underline"
                    >
                      <span>看趋势</span>
                      <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                    </Link>
                  </div>
                </div>

                <div className="ol-metric-well grid grid-cols-2 gap-3 px-4 py-3">
                  <div>
                    <div className="text-[11px] text-muted-foreground">总资产 ({ccy})</div>
                    <div className="mt-0.5 text-[15px] font-semibold text-foreground tabular-nums">
                      {formatMaskedMoney(data.total_assets, privacyHidden)}
                    </div>
                  </div>
                  <div>
                    <div className="text-[11px] text-muted-foreground">总负债 ({ccy})</div>
                    <div
                      className={`mt-0.5 text-[15px] font-semibold tabular-nums ${
                        isZeroAmount(data.liability_total) ? "text-foreground" : "text-danger"
                      }`}
                    >
                      {formatMaskedMoney(data.liability_total, privacyHidden)}
                    </div>
                  </div>
                </div>
              </div>

              {/* Right Zone: Refresh CTA + Balanced Secondary Metrics */}
              <div className="flex flex-col justify-between gap-3 lg:col-span-5">
                <div className="hidden items-center justify-end gap-2 lg:flex">
                  <button
                    type="button"
                    disabled={refreshing}
                    onClick={() => void load(true)}
                    aria-label="刷新今日总览"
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
                          投资与现金
                        </span>
                      </div>
                      <Link
                        href="/accounts"
                        className="text-xs font-semibold text-accent-ink hover:underline"
                      >
                        管账户 →
                      </Link>
                    </div>
                    <div className="mt-2.5 flex items-baseline justify-between gap-3">
                      <span className="text-[20px] font-bold tracking-[-0.02em] text-foreground tabular-nums">
                        {formatMaskedMoney(data.invest_total, privacyHidden)}
                      </span>
                      <span className="text-[11.5px] text-muted-foreground tabular-nums">
                        现金 {formatMaskedMoney(data.cash_total, privacyHidden)}
                      </span>
                    </div>
                  </article>

                  <article className="ol-surface-card ol-surface-card-interactive p-4">
                    <div className="flex items-center justify-between gap-2">
                      <div className="flex items-center gap-2.5">
                        <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
                          <ReceiptText className="h-4 w-4" />
                        </div>
                        <span className="text-[13px] font-semibold text-foreground">
                          今日消费支出
                        </span>
                      </div>
                      <Link
                        href="/ledger"
                        className="text-xs font-semibold text-accent-ink hover:underline"
                      >
                        去记账 →
                      </Link>
                    </div>
                    <div className="mt-2.5 flex items-baseline justify-between gap-3">
                      <span className="text-[20px] font-bold tracking-[-0.02em] text-foreground tabular-nums">
                        {formatMaskedMoney(data.today_expense, privacyHidden)}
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

          {/* Mid Dual Cards: Allocation Donut + Top 5 Movers */}
          <section className="grid grid-cols-1 gap-4 lg:grid-cols-5">
            <div className="ol-surface-card p-5 lg:col-span-2">
              <div className="flex items-center justify-between">
                <div>
                  <h2 className="text-[15.5px] font-bold text-foreground">资产大类占比</h2>
                  <p className="text-[12px] text-muted-foreground">按主币种 {ccy} 实时折算</p>
                </div>
                <Link
                  href="/trends"
                  className="inline-flex items-center gap-0.5 text-xs font-semibold text-accent-ink hover:underline"
                >
                  <span>历史趋势</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </Link>
              </div>

              <AllocationDonut
                items={data.allocation ?? []}
                totalAssets={data.total_assets}
                baseCurrency={ccy}
                privacyHidden={privacyHidden}
              />
            </div>

            <div className="ol-surface-card p-5 lg:col-span-3">
              <div className="flex items-center justify-between">
                <div>
                  <h2 className="text-[15.5px] font-bold text-foreground">今日异动持仓 Top 5</h2>
                  <p className="text-[12px] text-muted-foreground">按当日绝对盈亏额排序</p>
                </div>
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
                    description="录入股票、公募基金、QDII 或加密货币持仓后，将在此追踪当日异动排名。"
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
                  {data.top_movers.map((m) => (
                    <div
                      key={`${m.asset_id}-${m.symbol}`}
                      className="flex items-center justify-between gap-3 py-3 text-xs"
                    >
                      <div className="min-w-0">
                        <div className="flex items-center gap-1.5">
                          <span className="truncate text-[13.5px] font-semibold text-foreground">
                            {m.name}
                          </span>
                          <QdiiEstimateBadge
                            isEstimated={m.is_estimated}
                            valuationDetail={m.valuation_detail}
                          />
                        </div>
                        <div className="mt-0.5 font-mono text-[11.5px] text-muted-foreground tabular-nums">
                          {m.symbol} · 现价 {formatGroupedDecimal(trimTrailingZeros(m.latest_price, 2))}
                        </div>
                      </div>
                      <div className="shrink-0 text-right">
                        <div
                          className={`text-[13.5px] font-semibold tabular-nums ${pnlClass(m.today_pnl_base)}`}
                        >
                          {formatMaskedMoney(formatSigned(m.today_pnl_base), privacyHidden)}
                        </div>
                        <div className={`mt-0.5 text-[11.5px] tabular-nums ${pnlClass(m.change_pct)}`}>
                          {m.change_pct ? `${formatSigned(m.change_pct)}%` : "--"}
                        </div>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </section>

          {/* Bottom Card: Today Expenses */}
          <section className="ol-surface-card p-5">
            <div className="flex items-center justify-between">
              <div>
                <h2 className="text-[15.5px] font-bold text-foreground">今日消费流水</h2>
                <p className="text-[12px] text-muted-foreground">已自动过滤投资联动扣款</p>
              </div>
              <Link
                href="/ledger"
                className="inline-flex items-center gap-0.5 text-xs font-semibold text-accent-ink hover:underline"
              >
                <span>前往消费账本</span>
                <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
              </Link>
            </div>
            {!data.today_expenses || data.today_expenses.length === 0 ? (
              <div className="mt-4">
                <EmptyState
                  icon={ReceiptText}
                  title="今日暂无消费支出记录"
                  description="点击顶栏「记一笔」或按快捷键 ⌘J，3 秒完成日常消费录入。"
                  compact
                />
              </div>
            ) : (
              <div className="mt-3 divide-y divide-border">
                {data.today_expenses.map((tx) => (
                  <div
                    key={tx.id}
                    className="flex items-center justify-between gap-3 py-3 text-xs"
                  >
                    <div className="min-w-0">
                      <div className="truncate text-[13px] font-medium text-foreground">
                        {tx.category_name ?? "未分类"}
                        {tx.note ? (
                          <span className="ml-2 font-normal text-muted-foreground">{tx.note}</span>
                        ) : null}
                      </div>
                      <div className="mt-0.5 text-[11.5px] text-muted-foreground tabular-nums">
                        {tx.account_name} ·{" "}
                        {new Date(tx.occurred_at).toLocaleTimeString("zh-CN", {
                          hour: "2-digit",
                          minute: "2-digit",
                          hour12: false,
                        })}
                      </div>
                    </div>
                    <div className="shrink-0 text-[13.5px] font-semibold text-foreground tabular-nums">
                      -{formatMaskedMoney(tx.amount, privacyHidden)} {tx.currency}
                    </div>
                  </div>
                ))}
              </div>
            )}
          </section>
        </>
      ) : null}
    </main>
  );
}
