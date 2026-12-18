"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { toast } from "sonner";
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
import { type PositionsSummaryOut, fetchPositions } from "@/lib/api/investments";
import { GLOBAL_REFRESH_EVENT, reportMarketHealth } from "@/lib/market-status";
import { animatePanelReveal } from "@/lib/motion";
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
  const [positionsSummary, setPositionsSummary] = useState<PositionsSummaryOut | null>(null);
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
  const [error, setError] = useState<string | null>(null);
  const panelRef = useRef<HTMLDivElement | null>(null);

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
      setPositionsSummary(posRes.summary);
      setCached(key, res);
      const pts = res.points ?? [];
      setSelectedDate(res.latest_settled_date ?? (pts.length > 0 ? pts[pts.length - 1].date : null));
      const symMap: Record<string, string> = {};
      for (const p of posRes.items ?? []) {
        symMap[p.symbol.toUpperCase()] = p.position_id;
      }
      setSymbolToPosId(symMap);
      const staleCnt = (posRes.items ?? []).filter((p) => p.stale).length;
      reportMarketHealth({
        status: staleCnt > 0 ? "stale" : "live",
        staleCount: staleCnt,
      });
    } catch (err: unknown) {
      const msg =
        err instanceof ApiError && err.status === 401
          ? "请先登录后查看统计。"
          : err instanceof ApiError
            ? err.message
            : "加载投资统计失败";
      setError(msg);
      if (!(err instanceof ApiError && err.status === 401)) {
        reportMarketHealth({ status: "error", message: msg });
      }
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadInvestmentStats(range);
  }, [loadInvestmentStats, range]);

  useEffect(() => {
    const onDataChanged = () => void loadInvestmentStats(range);
    const onGlobalRefresh = () => void loadInvestmentStats(range);
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    window.addEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    return () => {
      window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
      window.removeEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    };
  }, [loadInvestmentStats, range]);

  useEffect(() => {
    animatePanelReveal(panelRef.current);
  }, [section]);

  async function handleBackfill30d() {
    setBackfilling(true);
    setError(null);
    try {
      const res = await backfillSnapshots({
        start_date: isoDateDaysAgo(30),
        end_date: isoDateDaysAgo(0),
        fetch_official_nav: true,
      });
      toast.success(
        `已重算 ${res.snapshots_recalculated} 天历史快照（同步多市场行情 ${res.nav_bars_upserted} 条）`,
      );
      await loadInvestmentStats(range);
    } catch (err: unknown) {
      const msg = err instanceof ApiError ? err.message : "回补历史行情与快照失败";
      setError(msg);
      toast.error(msg);
    } finally {
      setBackfilling(false);
    }
  }

  return (
    <main className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div className="min-w-0 flex-1">
          <PageBanner
            title="统计"
            description="投资收益与日常收支分开统计，右上角切换"
          />
        </div>

        {/* Sticky top-right module switch: stays anchored regardless of tab sub-actions */}
        <div className="sticky top-[68px] z-20 shrink-0 self-start">
          <div className="rounded-[var(--radius)] bg-background/85 p-1 backdrop-blur-md">
            <SegmentedControl
              ariaLabel="切换统计模块"
              value={section}
              onChange={setSection}
              options={[
                { value: "investment", label: "投资统计" },
                { value: "expense", label: "收支统计" },
              ]}
            />
          </div>
        </div>
      </div>

      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

      <div ref={panelRef}>
        {section === "investment" ? (
          <InvestmentStatsPanel
            data={data}
            positionsSummary={positionsSummary}
            loading={loading}
            backfilling={backfilling}
            onBackfill30d={() => void handleBackfill30d()}
            onRefresh={() => void loadInvestmentStats(range)}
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
      </div>

      <PositionDetailDrawer
        positionId={detailPositionId}
        onClose={() => setDetailPositionId(null)}
      />
    </main>
  );
}
