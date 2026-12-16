"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import {
  ArrowUpRight,
  BarChart3,
  Briefcase,
  Eye,
  EyeOff,
  ReceiptText,
  RefreshCw,
  Settings,
} from "lucide-react";
import {
  formatSigned,
  maskAmount,
  pnlClass,
  trimTrailingZeros,
} from "@/components/investments/positions-table";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { ApiError } from "@/lib/api/client";
import { type DashboardTodayResponse, fetchDashboardToday } from "@/lib/api/dashboard";

export function TodayOverview() {
  const [data, setData] = useState<DashboardTodayResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [unauthed, setUnauthed] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [privacyHidden, setPrivacyHidden] = useState(false);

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
          <Link
            href="/trends"
            className="inline-flex items-center gap-1.5 border border-border bg-surface px-3 py-2 text-xs font-medium text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            <BarChart3 className="h-3.5 w-3.5 text-primary" aria-hidden="true" />
            <span>每日统计</span>
          </Link>
          <Link
            href="/investments"
            className="inline-flex items-center gap-1.5 border border-border bg-surface px-3 py-2 text-xs font-medium text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            <Briefcase className="h-3.5 w-3.5 text-primary" aria-hidden="true" />
            <span>投资持仓</span>
          </Link>
          <Link
            href="/ledger"
            className="inline-flex items-center gap-1.5 border border-border bg-surface px-3 py-2 text-xs font-medium text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            <ReceiptText className="h-3.5 w-3.5 text-primary" aria-hidden="true" />
            <span>消费账本</span>
          </Link>
          <button
            type="button"
            onClick={() => setPrivacyHidden((p) => !p)}
            aria-label={privacyHidden ? "显示真实金额" : "隐藏真实金额"}
            className="border border-border bg-surface p-2 text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            {privacyHidden ? (
              <EyeOff className="h-4 w-4" aria-hidden="true" />
            ) : (
              <Eye className="h-4 w-4" aria-hidden="true" />
            )}
          </button>
          <button
            type="button"
            disabled={refreshing}
            onClick={() => void load(true)}
            aria-label="刷新今日总览"
            className="border border-border bg-surface p-2 text-foreground hover:border-primary disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
          >
            <RefreshCw className={`h-4 w-4 ${refreshing ? "animate-spin" : ""}`} aria-hidden="true" />
          </button>
          <Link
            href="/settings"
            aria-label="系统设置"
            className="border border-border bg-surface p-2 text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            <Settings className="h-4 w-4" aria-hidden="true" />
          </Link>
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
        <div
          className="border border-border bg-surface p-10 text-center text-sm text-muted-foreground"
          style={{ borderRadius: "var(--radius)" }}
        >
          正在聚合账户余额、多市场行情与今日消费...
        </div>
      ) : data ? (
        <>
          <section className="grid grid-cols-2 gap-3 lg:grid-cols-4">
            <div
              className="border border-border bg-surface p-4"
              style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
            >
              <div className="text-xs text-muted-foreground">总净资产 ({ccy})</div>
              <div className="mt-1.5 text-2xl font-semibold text-foreground tabular-nums">
                {maskAmount(data.net_worth, privacyHidden)}
              </div>
              <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
                总资产 {maskAmount(data.total_assets, privacyHidden)} · 负债{" "}
                {maskAmount(data.liability_total, privacyHidden)}
              </div>
            </div>

            <div
              className="border border-border bg-surface p-4"
              style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
            >
              <div className="text-xs text-muted-foreground">今日投资盈亏 ({ccy})</div>
              <div className={`mt-1.5 text-2xl font-semibold tabular-nums ${pnlClass(data.today_pnl)}`}>
                {maskAmount(formatSigned(data.today_pnl), privacyHidden)}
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

              {!data.allocation || data.allocation.length === 0 ? (
                <p className="mt-4 text-xs text-muted-foreground">暂无资产分布数据。</p>
              ) : (
                <div className="mt-4 space-y-3">
                  {data.allocation.map((item) => {
                    const pct = Math.min(100, Math.max(0, Number(item.ratio) * 100));
                    return (
                      <div key={item.category}>
                        <div className="flex items-center justify-between text-xs">
                          <span className="font-medium text-foreground">{item.label}</span>
                          <span className="text-muted-foreground tabular-nums">
                            {maskAmount(item.amount, privacyHidden)} ({pct.toFixed(1)}%)
                          </span>
                        </div>
                        <div
                          className="mt-1.5 h-2 w-full overflow-hidden bg-background"
                          style={{ borderRadius: "calc(var(--radius) * 0.5)" }}
                        >
                          <div
                            className="h-full bg-primary transition-all"
                            style={{ width: `${pct}%` }}
                          />
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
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
