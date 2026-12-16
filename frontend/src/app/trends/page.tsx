"use client";

import Link from "next/link";
import { useCallback, useEffect, useMemo, useState } from "react";
import { Calendar, History, RefreshCw } from "lucide-react";
import {
  DailyPnlHeatmap,
  MonthlyCompareBars,
  NetWorthCurveChart,
} from "@/components/dashboard/trends-charts";
import { formatSigned, maskAmount, pnlClass } from "@/components/investments/positions-table";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError } from "@/lib/api/client";
import {
  type DashboardTrendsResponse,
  type TrendRange,
  backfillSnapshots,
  fetchDashboardTrends,
} from "@/lib/api/dashboard";
import { useThemePrefs } from "@/lib/theme";

const RANGES: { key: TrendRange; label: string }[] = [
  { key: "7d", label: "7D" },
  { key: "30d", label: "30D" },
  { key: "ytd", label: "YTD" },
  { key: "all", label: "ALL" },
];

function isoDateDaysAgo(days: number): string {
  const dt = new Date();
  dt.setDate(dt.getDate() - days);
  return dt.toISOString().slice(0, 10);
}

export default function TrendsPage() {
  const { privacyHidden } = useThemePrefs();
  const [range, setRange] = useState<TrendRange>("30d");
  const [data, setData] = useState<DashboardTrendsResponse | null>(() =>
    getCached<DashboardTrendsResponse>("dashboard:trends:30d"),
  );
  const [selectedDate, setSelectedDate] = useState<string | null>(() => {
    const cached = getCached<DashboardTrendsResponse>("dashboard:trends:30d");
    const lastPt =
      cached?.points && cached.points.length > 0 ? cached.points[cached.points.length - 1] : null;
    return lastPt ? lastPt.date : null;
  });
  const [loading, setLoading] = useState(
    () => !getCached<DashboardTrendsResponse>("dashboard:trends:30d"),
  );
  const [backfilling, setBackfilling] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async (r: TrendRange) => {
    const key = `dashboard:trends:${r}`;
    const cached = getCached<DashboardTrendsResponse>(key);
    if (cached) {
      setData(cached);
      const lastCached =
        cached.points && cached.points.length > 0 ? cached.points[cached.points.length - 1] : null;
      setSelectedDate(lastCached ? lastCached.date : null);
      setLoading(false);
    } else {
      setLoading(true);
    }
    setError(null);
    try {
      const res = await fetchDashboardTrends(r);
      setData(res);
      setCached(key, res);
      const lastPt = res.points && res.points.length > 0 ? res.points[res.points.length - 1] : null;
      setSelectedDate(lastPt ? lastPt.date : null);
    } catch (err: unknown) {
      setError(
        err instanceof ApiError && err.status === 401
          ? "请先登录后查看每日统计与趋势。"
          : err instanceof ApiError
            ? err.message
            : "加载趋势数据失败",
      );
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load(range);
  }, [load, range]);

  async function handleBackfill30d() {
    setBackfilling(true);
    setNotice(null);
    setError(null);
    try {
      const res = await backfillSnapshots({
        start_date: isoDateDaysAgo(29),
        end_date: isoDateDaysAgo(0),
        fetch_official_nav: true,
      });
      setNotice(
        `已重算 ${res.snapshots_recalculated} 天历史快照（同步官方净值 ${res.nav_bars_upserted} 条）`,
      );
      await load(range);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "回补历史快照失败");
    } finally {
      setBackfilling(false);
    }
  }

  const selectedPoint = useMemo(() => {
    if (!data?.points || !selectedDate) return null;
    return data.points.find((p) => p.date === selectedDate) ?? null;
  }, [data, selectedDate]);

  const ccy = data?.base_currency ?? "CNY";

  return (
    <main className="mx-auto max-w-6xl space-y-5 px-3 py-5 sm:px-6 sm:py-8">
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <div className="flex items-center gap-2 text-xs text-muted-foreground">
            <Link href="/" className="hover:text-primary">
              今日总览
            </Link>
            <span>/</span>
            <span className="font-medium text-foreground">每日统计与趋势</span>
          </div>
          <h1 className="mt-1 text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            净资产曲线与每日收益
          </h1>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <div
            className="inline-flex overflow-hidden border border-border bg-surface text-xs"
            style={{ borderRadius: "var(--radius)" }}
          >
            {RANGES.map((r) => (
              <button
                key={r.key}
                type="button"
                onClick={() => setRange(r.key)}
                className={`px-3 py-1.5 font-medium ${
                  range === r.key
                    ? "bg-primary text-primary-foreground"
                    : "text-muted-foreground hover:text-foreground"
                }`}
              >
                {r.label}
              </button>
            ))}
          </div>

          <button
            type="button"
            disabled={backfilling}
            onClick={() => void handleBackfill30d()}
            className="inline-flex items-center gap-1.5 border border-border bg-surface px-3 py-2 text-xs font-medium text-foreground hover:border-primary disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
          >
            <History className={`h-3.5 w-3.5 ${backfilling ? "animate-spin" : ""}`} aria-hidden="true" />
            <span>{backfilling ? "回补中..." : "回补近 30 天快照"}</span>
          </button>

          <button
            type="button"
            onClick={() => void load(range)}
            aria-label="刷新趋势"
            className="border border-border bg-surface p-2 text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            <RefreshCw className={`h-4 w-4 ${loading ? "animate-spin" : ""}`} aria-hidden="true" />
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
      {notice ? (
        <div
          className="border border-primary/30 bg-primary/10 px-4 py-2.5 text-xs text-primary"
          style={{ borderRadius: "var(--radius)" }}
        >
          {notice}
        </div>
      ) : null}

      <section className="grid grid-cols-1 gap-3 md:grid-cols-3">
        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="text-xs text-muted-foreground">区间累计投资盈亏 ({ccy})</div>
          <div
            className={`mt-1.5 text-xl font-semibold tabular-nums ${pnlClass(data?.total_pnl_in_range)}`}
          >
            {maskAmount(formatSigned(data?.total_pnl_in_range ?? "0.00"), privacyHidden)}
          </div>
          <div className="mt-1 text-[11px] text-muted-foreground">已剔除买入/卖出净入金干扰</div>
        </div>

        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="text-xs text-muted-foreground">区间累计消费支出 ({ccy})</div>
          <div className="mt-1.5 text-xl font-semibold text-foreground tabular-nums">
            {maskAmount(data?.total_expense_in_range ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
            共 {data?.points?.length ?? 0} 个日切快照点
          </div>
        </div>

        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="flex items-center gap-1.5 text-xs text-muted-foreground">
            <Calendar className="h-3.5 w-3.5 text-primary" aria-hidden="true" />
            <span>选中日期下钻：{selectedPoint ? selectedPoint.date : "--"}</span>
          </div>
          {selectedPoint ? (
            <div className="mt-2 grid grid-cols-2 gap-x-3 gap-y-1 text-xs tabular-nums">
              <span className="text-muted-foreground">净资产</span>
              <span className="text-right font-semibold text-foreground">
                {maskAmount(selectedPoint.net_worth, privacyHidden)}
              </span>
              <span className="text-muted-foreground">当日盈亏</span>
              <span className={`text-right font-semibold ${pnlClass(selectedPoint.daily_pnl)}`}>
                {maskAmount(formatSigned(selectedPoint.daily_pnl), privacyHidden)}
              </span>
              <span className="text-muted-foreground">当日消费</span>
              <span className="text-right text-foreground">
                {maskAmount(selectedPoint.daily_expense, privacyHidden)}
              </span>
            </div>
          ) : (
            <p className="mt-2 text-xs text-muted-foreground">点击下方曲线或日历格子查看明细</p>
          )}
        </div>
      </section>

      <section
        className="border border-border bg-surface p-4 sm:p-5"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
      >
        <h2 className="text-sm font-semibold text-foreground">净资产历史面积曲线 ({ccy})</h2>
        <div className="mt-3">
          <NetWorthCurveChart
            points={data?.points ?? []}
            selectedDate={selectedDate}
            onSelectDate={setSelectedDate}
            privacyHidden={privacyHidden}
          />
        </div>
      </section>

      <section className="grid grid-cols-1 gap-4 lg:grid-cols-5">
        <div
          className="border border-border bg-surface p-4 sm:p-5 lg:col-span-3"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <h2 className="text-sm font-semibold text-foreground">每日收益红绿日历</h2>
          <div className="mt-3">
            <DailyPnlHeatmap
              points={data?.points ?? []}
              selectedDate={selectedDate}
              onSelectDate={setSelectedDate}
              privacyHidden={privacyHidden}
            />
          </div>
        </div>

        <div
          className="border border-border bg-surface p-4 sm:p-5 lg:col-span-2"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <h2 className="text-sm font-semibold text-foreground">月度投资收益 vs 消费支出</h2>
          <div className="mt-3">
            <MonthlyCompareBars
              items={data?.monthly_compare ?? []}
              privacyHidden={privacyHidden}
            />
          </div>
        </div>
      </section>
    </main>
  );
}
