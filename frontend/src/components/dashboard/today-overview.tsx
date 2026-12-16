"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import { ArrowUpRight, RefreshCw } from "lucide-react";
import { AllocationDonut } from "@/components/dashboard/allocation-donut";
import {
  formatSigned,
  maskAmount,
  pnlClass,
  trimTrailingZeros,
} from "@/components/investments/positions-table";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import { ApiError } from "@/lib/api/client";
import { type DashboardTodayResponse, fetchDashboardToday } from "@/lib/api/dashboard";
import { useThemePrefs } from "@/lib/theme";

export function TodayOverview() {
  const { privacyHidden } = useThemePrefs();
  const [data, setData] = useState<DashboardTodayResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [unauthed, setUnauthed] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async (forceRefresh = false) => {
    if (forceRefresh) setRefreshing(true);
    setError(null);
    setUnauthed(false);
    try {
      const res = await fetchDashboardToday(forceRefresh);
      setData(res);
    } catch (err: unknown) {
      if (err instanceof ApiError && err.status === 401) {
        setUnauthed(true);
      } else {
        setError(err instanceof ApiError ? err.message : "加载今日总览失败");
      }
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }, []);

  useEffect(() => {
    void load(false);
  }, [load]);

  if (unauthed) {
    return (
      <main className="mx-auto flex min-h-screen max-w-4xl flex-col justify-center gap-6 px-4 py-12 sm:px-6">
        <div
          className="border border-border bg-surface p-6 sm:p-8"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <p className="text-xs font-medium tracking-wider text-muted-foreground uppercase">
            OneLedger · Personal Wealth &amp; Ledger
          </p>
          <h1 className="mt-2 text-2xl font-semibold tracking-tight text-foreground">
            个人全资产记账与投资追踪
          </h1>
          <p className="mt-3 text-sm leading-relaxed text-muted-foreground">
            请先登录或完成首次管理员初始化，进入今日资产总览、每日统计趋势、多市场持仓与消费账本。
          </p>
          <div className="mt-6 flex flex-wrap gap-3">
            <Link
              href="/login"
              className="bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90"
              style={{ borderRadius: "var(--radius)" }}
            >
              登录账本
            </Link>
            <Link
              href="/setup"
              className="border border-border bg-background px-4 py-2 text-sm text-foreground hover:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              首次初始化
            </Link>
          </div>
        </div>
      </main>
    );
  }

  const ccy = data?.base_currency ?? "CNY";

  return (
    <main className="mx-auto max-w-6xl space-y-5 px-3 py-5 sm:px-6 sm:py-8">
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <p className="text-xs font-medium tracking-wider text-muted-foreground uppercase">
            OneLedger · 今日总览
          </p>
          <h1 className="mt-1 text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            资产与收支驾驶舱
          </h1>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            disabled={refreshing}
            onClick={() => void load(true)}
            aria-label="刷新今日总览"
            className="inline-flex items-center gap-1.5 border border-border bg-surface px-3 py-2 text-xs font-medium text-foreground hover:border-primary disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
          >
            <RefreshCw className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`} aria-hidden="true" />
            <span>刷新数据</span>
          </button>
        </div>
      </header>

      {error ? (
        <div
          className="border border-pnl-up/40 bg-surface px-4 py-3 text-sm text-pnl-up"
          style={{ borderRadius: "var(--radius)" }}
        >
          {error}
        </div>
      ) : null}

      {loading ? (
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
          {[0, 1, 2, 3].map((idx) => (
            <div
              key={idx}
              className="border border-border bg-surface p-4"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="ol-shimmer-line h-3 w-20 rounded" />
              <div className="ol-shimmer-line mt-3 h-7 w-28 rounded" />
              <div className="ol-shimmer-line mt-2 h-3 w-24 rounded" />
            </div>
          ))}
        </div>
      ) : data ? (
        <>
          <section className="grid grid-cols-2 gap-3 lg:grid-cols-4">
            <SpotlightCard className="p-4">
              <div className="text-xs text-muted-foreground">总净资产 ({ccy})</div>
              <div className="mt-1.5 text-2xl font-semibold text-foreground">
                <RollingNumber value={data.net_worth} hidden={privacyHidden} />
              </div>
              <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
                总资产 {maskAmount(data.total_assets, privacyHidden)} · 负债{" "}
                {maskAmount(data.liability_total, privacyHidden)}
              </div>
            </SpotlightCard>

            <div
              className="border border-border bg-surface p-4"
              style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
            >
              <div className="text-xs text-muted-foreground">今日投资盈亏 ({ccy})</div>
              <div className={`mt-1.5 text-2xl font-semibold ${pnlClass(data.today_pnl)}`}>
                <RollingNumber value={formatSigned(data.today_pnl)} hidden={privacyHidden} />
              </div>
              <div className="mt-1 flex items-center gap-1.5 text-[11px]">
                <span className={`tabular-nums ${pnlClass(data.today_pnl_pct)}`}>
                  {data.today_pnl_pct ? `${formatSigned(data.today_pnl_pct)}%` : "--"}
                </span>
                {data.has_estimated ? (
                  <span className="text-muted-foreground">· 含 QDII 估价</span>
                ) : null}
              </div>
            </div>

            <div
              className="border border-border bg-surface p-4"
              style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
            >
              <div className="text-xs text-muted-foreground">投资市值 / 现金</div>
              <div className="mt-1.5 text-2xl font-semibold text-foreground tabular-nums">
                {maskAmount(data.invest_total, privacyHidden)}
              </div>
              <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
                现金与活期 {maskAmount(data.cash_total, privacyHidden)}
              </div>
            </div>

            <div
              className="border border-border bg-surface p-4"
              style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
            >
              <div className="text-xs text-muted-foreground">今日消费 ({ccy})</div>
              <div className="mt-1.5 text-2xl font-semibold text-foreground tabular-nums">
                {maskAmount(data.today_expense, privacyHidden)}
              </div>
              <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
                今日收入 {maskAmount(data.today_income, privacyHidden)}
              </div>
            </div>
          </section>

          <section className="grid grid-cols-1 gap-4 lg:grid-cols-5">
            <div
              className="border border-border bg-surface p-4 sm:p-5 lg:col-span-2"
              style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
            >
              <div className="flex items-center justify-between">
                <h2 className="text-sm font-semibold text-foreground">资产大类占比</h2>
                <Link
                  href="/trends"
                  className="inline-flex items-center gap-0.5 text-xs text-primary hover:underline"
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

            <div
              className="border border-border bg-surface p-4 sm:p-5 lg:col-span-3"
              style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
            >
              <div className="flex items-center justify-between">
                <h2 className="text-sm font-semibold text-foreground">今日异动持仓 Top 5</h2>
                <Link
                  href="/investments"
                  className="inline-flex items-center gap-0.5 text-xs text-primary hover:underline"
                >
                  <span>全部持仓</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </Link>
              </div>

              {!data.top_movers || data.top_movers.length === 0 ? (
                <p className="mt-4 text-xs text-muted-foreground">
                  暂无活跃持仓，前往“投资持仓”录入第一笔资产。
                </p>
              ) : (
                <div className="mt-3 divide-y divide-border">
                  {data.top_movers.map((m) => (
                    <div
                      key={`${m.asset_id}-${m.symbol}`}
                      className="flex items-center justify-between gap-3 py-2.5 text-xs"
                    >
                      <div className="min-w-0">
                        <div className="flex items-center gap-1.5">
                          <span className="truncate font-semibold text-foreground">{m.name}</span>
                          <QdiiEstimateBadge
                            isEstimated={m.is_estimated}
                            valuationDetail={m.valuation_detail}
                          />
                        </div>
                        <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                          {m.symbol} · 现价 {trimTrailingZeros(m.latest_price, 2)}
                        </div>
                      </div>
                      <div className="shrink-0 text-right">
                        <div className={`font-semibold tabular-nums ${pnlClass(m.today_pnl_base)}`}>
                          {maskAmount(formatSigned(m.today_pnl_base), privacyHidden)}
                        </div>
                        <div className={`mt-0.5 text-[11px] tabular-nums ${pnlClass(m.change_pct)}`}>
                          {m.change_pct ? `${formatSigned(m.change_pct)}%` : "--"}
                        </div>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </section>

          <section
            className="border border-border bg-surface p-4 sm:p-5"
            style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
          >
            <div className="flex items-center justify-between">
              <h2 className="text-sm font-semibold text-foreground">今日消费流水</h2>
              <Link
                href="/ledger"
                className="inline-flex items-center gap-0.5 text-xs text-primary hover:underline"
              >
                <span>去记一笔</span>
                <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
              </Link>
            </div>
            {!data.today_expenses || data.today_expenses.length === 0 ? (
              <p className="mt-3 text-xs text-muted-foreground">今日暂无消费支出记录。</p>
            ) : (
              <div className="mt-3 divide-y divide-border">
                {data.today_expenses.map((tx) => (
                  <div
                    key={tx.id}
                    className="flex items-center justify-between gap-3 py-2.5 text-xs"
                  >
                    <div className="min-w-0">
                      <div className="truncate font-medium text-foreground">
                        {tx.category_name ?? "未分类"}
                        {tx.note ? (
                          <span className="ml-2 font-normal text-muted-foreground">{tx.note}</span>
                        ) : null}
                      </div>
                      <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                        {tx.account_name} ·{" "}
                        {new Date(tx.occurred_at).toLocaleTimeString("zh-CN", {
                          hour: "2-digit",
                          minute: "2-digit",
                          hour12: false,
                        })}
                      </div>
                    </div>
                    <div className="shrink-0 font-semibold text-foreground tabular-nums">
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
