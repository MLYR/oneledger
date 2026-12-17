"use client";

import { useCallback, useEffect, useState } from "react";
import { History, RefreshCw } from "lucide-react";
import { PositionDetailDrawer } from "@/components/investments/position-detail-drawer";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { ExpenseStatsPanel } from "@/components/trends/expense-stats-panel";
import { InvestmentStatsPanel } from "@/components/trends/investment-stats-panel";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError } from "@/lib/api/client";
import {
  type DashboardTrendsResponse,
  type TrendRange,
  backfillSnapshots,
  fetchInvestmentStats,
} from "@/lib/api/dashboard";
import { fetchPositions } from "@/lib/api/investments";
import { useThemePrefs } from "@/lib/theme";

function isoDateDaysAgo(days: number): string {
  const dt = new Date();
  dt.setDate(dt.getDate() - days);
  return dt.toISOString().slice(0, 10);
}

export default function TrendsPage() {
  const { privacyHidden } = useThemePrefs();
  const [section, setSection] = useState<"investment" | "expense">("investment");
  const [range, setRange] = useState<TrendRange>("all");
  const [data, setData] = useState<DashboardTrendsResponse | null>(() =>
    getCached<DashboardTrendsResponse>("dashboard:investment-stats:all"),
  );
  const [selectedDate, setSelectedDate] = useState<string | null>(() => {
    const cached = getCached<DashboardTrendsResponse>("dashboard:investment-stats:all");
    if (cached?.latest_settled_date) return cached.latest_settled_date;
    const pts = cached?.points ?? [];
    return pts.length > 0 ? pts[pts.length - 1].date : null;
  });
  const [symbolToPosId, setSymbolToPosId] = useState<Record<string, string>>({});
  const [detailPositionId, setDetailPositionId] = useState<string | null>(null);
  const [loading, setLoading] = useState(
    () => !getCached<DashboardTrendsResponse>("dashboard:investment-stats:all"),
  );
  const [backfilling, setBackfilling] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const loadInvestmentStats = useCallback(async (r: TrendRange) => {
    const key = `dashboard:investment-stats:${r}`;
    const cached = getCached<DashboardTrendsResponse>(key);
    if (cached) {
      setData(cached);
      const pts = cached.points ?? [];
      setSelectedDate(
        cached.latest_settled_date ?? (pts.length > 0 ? pts[pts.length - 1].date : null),
      );
      setLoading(false);
    } else {
      setLoading(true);
    }
    setError(null);
    try {
      const [res, posRes] = await Promise.all([
        fetchInvestmentStats(r),
        fetchPositions({ includeClosed: false }),
      ]);
      setData(res);
      setCached(key, res);
      const pts = res.points ?? [];
      setSelectedDate(res.latest_settled_date ?? (pts.length > 0 ? pts[pts.length - 1].date : null));
      const symMap: Record<string, string> = {};
      for (const p of posRes.items ?? []) {
        symMap[p.symbol.toUpperCase()] = p.position_id;
      }
      setSymbolToPosId(symMap);
    } catch (err: unknown) {
      setError(
        err instanceof ApiError && err.status === 401
          ? "请先登录后查看每日统计。"
          : err instanceof ApiError
            ? err.message
            : "加载每日投资统计失败",
      );
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadInvestmentStats(range);
  }, [loadInvestmentStats, range]);

  useEffect(() => {
    const onDataChanged = () => void loadInvestmentStats(range);
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    return () => window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
  }, [loadInvestmentStats, range]);

  async function handleBackfill30d() {
    setBackfilling(true);
    setNotice(null);
    setError(null);
    try {
      const res = await backfillSnapshots({
        start_date: isoDateDaysAgo(30),
        end_date: isoDateDaysAgo(0),
        fetch_official_nav: true,
      });
      setNotice(
        `已重算 ${res.snapshots_recalculated} 天历史快照（同步多市场行情 ${res.nav_bars_upserted} 条）`,
      );
      await loadInvestmentStats(range);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "回补历史行情与快照失败");
    } finally {
      setBackfilling(false);
    }
  }

  return (
    <main className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <PageBanner
        title="每日统计"
        description="投资统计与日常收支统计彻底分离：查看投资日历/周期/台账与品种归因，或下钻纯消费支出"
        actions={
          <>
            <SegmentedControl
              ariaLabel="切换每日统计模块"
              value={section}
              onChange={setSection}
              options={[
                { value: "investment", label: "投资统计" },
                { value: "expense", label: "收支统计" },
              ]}
            />
            {section === "investment" ? (
              <>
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
                  <span>{backfilling ? "同步回补中..." : "同步行情并重算"}</span>
                </button>
                <button
                  type="button"
                  onClick={() => void loadInvestmentStats(range)}
                  aria-label="刷新投资统计"
                  className="ol-tool-btn w-[34px] px-0"
                >
                  <RefreshCw
                    className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`}
                    aria-hidden="true"
                  />
                </button>
              </>
            ) : null}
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

      {section === "investment" ? (
        <InvestmentStatsPanel
          data={data}
          loading={loading}
          range={range}
          onRangeChange={setRange}
          selectedDate={selectedDate}
          onSelectDate={setSelectedDate}
          onOpenPositionDetail={(pid) => setDetailPositionId(pid)}
          symbolToPositionId={symbolToPosId}
          privacyHidden={privacyHidden}
        />
      ) : (
        <ExpenseStatsPanel privacyHidden={privacyHidden} />
      )}

      <PositionDetailDrawer
        positionId={detailPositionId}
        onClose={() => setDetailPositionId(null)}
      />
    </main>
  );
}
