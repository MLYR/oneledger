"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import {
  ArrowUpRight,
  Briefcase,
  ReceiptText,
  RefreshCw,
  TrendingUp,
  Wallet,
} from "lucide-react";
import { AllocationDonut } from "@/components/dashboard/allocation-donut";
import {
  formatSigned,
  maskAmount,
  pnlClass,
  trimTrailingZeros,
} from "@/components/investments/positions-table";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError } from "@/lib/api/client";
import { type DashboardTodayResponse, fetchDashboardToday } from "@/lib/api/dashboard";
import { useThemePrefs } from "@/lib/theme";

const TODAY_CACHE_KEY = "dashboard:today";

export function TodayOverview() {
  const { privacyHidden } = useThemePrefs();
  const [data, setData] = useState<DashboardTodayResponse | null>(() =>
    getCached<DashboardTodayResponse>(TODAY_CACHE_KEY),
  );
  const [loading, setLoading] = useState(() => !getCached<DashboardTodayResponse>(TODAY_CACHE_KEY));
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
      {/* Hero Header */}
      <header className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <h1 className="text-[22px] font-bold tracking-[-0.02em] text-foreground">
            个人资产工作台总览
          </h1>
          <p className="mt-1 text-[13px] text-muted-foreground">
            统一追踪跨市场投资持仓、实时估值、多账户可用资金与日常收支现金流
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <span className="hidden rounded-full border border-border bg-surface px-3 py-1 font-mono text-[11.5px] text-muted-foreground md:inline-block">
            Alt+1~5 切页 · ⌘K 搜索
          </span>
          <button
            type="button"
            disabled={refreshing}
            onClick={() => void load(true)}
            aria-label="刷新今日总览"
            className="ol-tool-btn disabled:opacity-50"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`} aria-hidden="true" />
            <span>刷新数据</span>
          </button>
        </div>
      </header>

      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

      {loading ? (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
          {[0, 1, 2, 3].map((idx) => (
            <div key={idx} className="ol-surface-card p-5">
              <div className="ol-shimmer-line h-3.5 w-24 rounded" />
              <div className="ol-shimmer-line mt-4 h-8 w-36 rounded" />
              <div className="ol-shimmer-line mt-4 h-12 w-full rounded-xl" />
            </div>
          ))}
        </div>
      ) : data ? (
        <>
          {/* 4 Hub-style KPI Cards */}
          <section className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
            <SpotlightCard className="flex flex-col gap-4 p-5">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-2.5">
                  <div className="ol-icon-badge" aria-hidden="true">
                    <Wallet className="h-[18px] w-[18px]" />
                  </div>
                  <div>
                    <div className="text-[14px] font-bold text-foreground">总净资产</div>
                    <div className="text-[11.5px] text-muted-foreground">主币种 {ccy}</div>
                  </div>
                </div>
                <span className="rounded-full border border-border bg-surface-subtle px-2.5 py-0.5 text-[11px] font-medium text-secondary-foreground">
                  实时
                </span>
              </div>

              <div className="text-[26px] font-bold leading-tight tracking-[-0.025em] text-foreground">
                <RollingNumber value={data.net_worth} hidden={privacyHidden} />
              </div>

              <div className="ol-metric-well grid grid-cols-2 gap-2.5 px-3.5 py-2.5">
                <div>
                  <div className="text-[11px] text-muted-foreground">总资产</div>
                  <div className="mt-0.5 text-[13px] font-semibold text-foreground tabular-nums">
                    {maskAmount(data.total_assets, privacyHidden)}
                  </div>
                </div>
                <div>
                  <div className="text-[11px] text-muted-foreground">总负债</div>
                  <div className="mt-0.5 text-[13px] font-semibold text-foreground tabular-nums">
                    {maskAmount(data.liability_total, privacyHidden)}
                  </div>
                </div>
              </div>
            </SpotlightCard>

            <article className="ol-surface-card ol-surface-card-interactive flex flex-col gap-4 p-5">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-2.5">
                  <div className="ol-icon-badge ol-icon-badge-ok" aria-hidden="true">
                    <TrendingUp className="h-[18px] w-[18px]" />
                  </div>
                  <div>
                    <div className="text-[14px] font-bold text-foreground">今日盈亏</div>
                    <div className="text-[11.5px] text-muted-foreground">投资组合估算</div>
                  </div>
                </div>
                {data.has_estimated ? (
                  <span className="rounded-full border border-accent-border bg-accent-soft px-2 py-0.5 text-[10.5px] font-medium text-accent-ink">
                    含 QDII 估
                  </span>
                ) : null}
              </div>

              <div
                className={`text-[26px] font-bold leading-tight tracking-[-0.025em] ${pnlClass(data.today_pnl)}`}
              >
                <RollingNumber value={formatSigned(data.today_pnl)} hidden={privacyHidden} />
              </div>

              <div className="ol-metric-well flex items-center justify-between px-3.5 py-2.5">
                <div>
                  <div className="text-[11px] text-muted-foreground">当日收益率</div>
                  <div
                    className={`mt-0.5 text-[13px] font-semibold tabular-nums ${pnlClass(data.today_pnl_pct)}`}
                  >
                    {data.today_pnl_pct ? `${formatSigned(data.today_pnl_pct)}%` : "--"}
                  </div>
                </div>
                <Link
                  href="/trends"
                  className="text-[12px] font-semibold text-accent-ink hover:underline"
                >
                  看趋势 →
                </Link>
              </div>
            </article>

            <article className="ol-surface-card ol-surface-card-interactive flex flex-col gap-4 p-5">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-2.5">
                  <div className="ol-icon-badge ol-icon-badge-teal" aria-hidden="true">
                    <Briefcase className="h-[18px] w-[18px]" />
                  </div>
                  <div>
                    <div className="text-[14px] font-bold text-foreground">投资与现金</div>
                    <div className="text-[11.5px] text-muted-foreground">资产结构分布</div>
                  </div>
                </div>
              </div>

              <div className="text-[26px] font-bold leading-tight tracking-[-0.025em] text-foreground tabular-nums">
                {maskAmount(data.invest_total, privacyHidden)}
              </div>

              <div className="ol-metric-well flex items-center justify-between px-3.5 py-2.5">
                <div>
                  <div className="text-[11px] text-muted-foreground">现金与活期</div>
                  <div className="mt-0.5 text-[13px] font-semibold text-foreground tabular-nums">
                    {maskAmount(data.cash_total, privacyHidden)}
                  </div>
                </div>
                <Link
                  href="/accounts"
                  className="text-[12px] font-semibold text-accent-ink hover:underline"
                >
                  管账户 →
                </Link>
              </div>
            </article>

            <article className="ol-surface-card ol-surface-card-interactive flex flex-col gap-4 p-5">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-2.5">
                  <div className="ol-icon-badge ol-icon-badge-warn" aria-hidden="true">
                    <ReceiptText className="h-[18px] w-[18px]" />
                  </div>
                  <div>
                    <div className="text-[14px] font-bold text-foreground">今日收支</div>
                    <div className="text-[11.5px] text-muted-foreground">日常消费流水</div>
                  </div>
                </div>
              </div>

              <div className="text-[26px] font-bold leading-tight tracking-[-0.025em] text-foreground tabular-nums">
                {maskAmount(data.today_expense, privacyHidden)}
              </div>

              <div className="ol-metric-well flex items-center justify-between px-3.5 py-2.5">
                <div>
                  <div className="text-[11px] text-muted-foreground">今日收入</div>
                  <div className="mt-0.5 text-[13px] font-semibold text-foreground tabular-nums">
                    {maskAmount(data.today_income, privacyHidden)}
                  </div>
                </div>
                <Link
                  href="/ledger"
                  className="text-[12px] font-semibold text-accent-ink hover:underline"
                >
                  记一笔 →
                </Link>
              </div>
            </article>
          </section>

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
                <p className="mt-5 text-xs text-muted-foreground">
                  暂无活跃持仓，前往“投资持仓”录入第一笔资产。
                </p>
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
                          {m.symbol} · 现价 {trimTrailingZeros(m.latest_price, 2)}
                        </div>
                      </div>
                      <div className="shrink-0 text-right">
                        <div
                          className={`text-[13.5px] font-semibold tabular-nums ${pnlClass(m.today_pnl_base)}`}
                        >
                          {maskAmount(formatSigned(m.today_pnl_base), privacyHidden)}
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
              <p className="mt-4 text-xs text-muted-foreground">今日暂无消费支出记录。</p>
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
                      -{maskAmount(tx.amount, privacyHidden)} {tx.currency}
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
