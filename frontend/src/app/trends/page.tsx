"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import { Calendar, History, ReceiptText, RefreshCw, TrendingUp } from "lucide-react";
import {
  DailyPnlHeatmap,
  MonthlyCompareBars,
  NetWorthCurveChart,
} from "@/components/dashboard/trends-charts";
import { pnlClass } from "@/components/investments/positions-table";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError } from "@/lib/api/client";
import {
  type DashboardTrendsResponse,
  type TrendRange,
  backfillSnapshots,
  fetchDashboardTrends,
} from "@/lib/api/dashboard";
import { formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";
import { useThemePrefs } from "@/lib/theme";

const RANGES: Array<{ value: TrendRange; label: string }> = [
  { value: "7d", label: "7D" },
  { value: "30d", label: "30D" },
  { value: "ytd", label: "YTD" },
  { value: "all", label: "ALL" },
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
    <main className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <PageBanner
        title="净资产曲线与每日收益"
        description="基于日切快照与官方净值回补生成历史曲线、每日红绿收益日历及月度收益消费对比"
        actions={
          <>
            <SegmentedControl
              ariaLabel="选择统计时间区间"
              options={RANGES}
              value={range}
              onChange={setRange}
            />

            <button
              type="button"
              disabled={backfilling}
              onClick={() => void handleBackfill30d()}
              className="ol-tool-btn"
            >
              <History
                className={`h-3.5 w-3.5 ${backfilling ? "animate-spin" : ""}`}
                aria-hidden="true"
              />
              <span>{backfilling ? "回补中..." : "回补近 30 天快照"}</span>
            </button>

            <button
              type="button"
              onClick={() => void load(range)}
              aria-label="刷新趋势"
              className="ol-tool-btn w-[34px] px-0"
            >
              <RefreshCw
                className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`}
                aria-hidden="true"
              />
            </button>
          </>
        }
      />

      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />
      <NoticeBanner
        message={notice}
        variant="success"
        autoHideMs={4500}
        onDismiss={() => setNotice(null)}
      />

      <section className="grid grid-cols-1 gap-4 md:grid-cols-3">
        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
              <TrendingUp className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">
              区间累计投资盈亏 ({ccy})
            </span>
          </div>
          <div
            className={`mt-3 text-2xl font-bold tracking-[-0.02em] tabular-nums ${pnlClass(data?.total_pnl_in_range)}`}
          >
            {formatSignedMaskedMoney(data?.total_pnl_in_range ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground">
            已剔除买入/卖出净入金干扰
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
              <ReceiptText className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">
              区间累计消费支出 ({ccy})
            </span>
          </div>
          <div className="mt-3 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {formatMaskedMoney(data?.total_expense_in_range ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            共 {data?.points?.length ?? 0} 个日切快照点
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2 text-xs font-medium text-muted-foreground">
            <div className="ol-icon-badge h-8 w-8" aria-hidden="true">
              <Calendar className="h-4 w-4" />
            </div>
            <span>选中日期下钻：{selectedPoint ? selectedPoint.date : "--"}</span>
          </div>
          {selectedPoint ? (
            <div className="ol-metric-well mt-3 grid grid-cols-2 gap-x-3 gap-y-1.5 px-3 py-2 text-xs tabular-nums">
              <span className="text-muted-foreground">净资产</span>
              <span className="text-right font-semibold text-foreground">
                {formatMaskedMoney(selectedPoint.net_worth, privacyHidden)}
              </span>
              <span className="text-muted-foreground">当日盈亏</span>
              <span className={`text-right font-semibold ${pnlClass(selectedPoint.daily_pnl)}`}>
                {formatSignedMaskedMoney(selectedPoint.daily_pnl, privacyHidden)}
              </span>
              <span className="text-muted-foreground">当日消费</span>
              <span className="text-right text-foreground">
                {formatMaskedMoney(selectedPoint.daily_expense, privacyHidden)}
              </span>
            </div>
          ) : (
            <p className="mt-3 text-xs text-muted-foreground">点击下方曲线或日历格子查看明细</p>
          )}
        </div>
      </section>

      <section className="ol-surface-card p-5">
        <h2 className="text-[15.5px] font-bold text-foreground">净资产历史面积曲线 ({ccy})</h2>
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
        <div className="ol-surface-card p-5 lg:col-span-3">
          <h2 className="text-[15.5px] font-bold text-foreground">每日收益红绿日历</h2>
          <div className="mt-3">
            <DailyPnlHeatmap
              points={data?.points ?? []}
              selectedDate={selectedDate}
              onSelectDate={setSelectedDate}
              privacyHidden={privacyHidden}
            />
          </div>
        </div>

        <div className="ol-surface-card p-5 lg:col-span-2">
          <h2 className="text-[15.5px] font-bold text-foreground">月度投资收益 vs 消费支出</h2>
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
