"use client";
// 统计中心页：按「总资产日历 / 投资统计 / 收支统计」分视角展示走势并支持 30 天快照回补。

import { useCallback, useEffect, useRef, useState } from "react";
import { toast } from "sonner";
import { PositionDetailDrawer } from "@/components/investments/position-detail-drawer";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { ExpenseStatsPanel } from "@/components/trends/expense-stats-panel";
import {
  type InvestmentDateQuery,
  InvestmentStatsPanel,
} from "@/components/trends/investment-stats-panel";
import { NetWorthCalendarPanel } from "@/components/trends/net-worth-calendar-panel";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError, isNetworkError } from "@/lib/api/client";
import {
  type DashboardTrendsResponse,
  backfillSnapshots,
  fetchInvestmentStats,
} from "@/lib/api/dashboard";
import {
  type PositionsResponse,
  type PositionsSummaryOut,
  fetchPositions,
} from "@/lib/api/investments";
import {
  GLOBAL_REFRESH_EVENT,
  beginGlobalRefreshActivity,
  endGlobalRefreshActivity,
  reportMarketHealth,
  reportMarketHealthFromMeta,
} from "@/lib/market-status";
import { animatePanelReveal, animateRefreshSettle } from "@/lib/motion";
import { useThemePrefs } from "@/lib/theme";

const POSITIONS_META_CACHE_KEY = "dashboard:positions-meta:active";
const ALL_STATS_KEY = "dashboard:investment-stats:all";

function isoDateDaysAgo(days: number): string {
  const dt = new Date();
  dt.setDate(dt.getDate() - days);
  const y = dt.getFullYear();
  const m = String(dt.getMonth() + 1).padStart(2, "0");
  const d = String(dt.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

function localMonthStr(): string {
  const dt = new Date();
  return `${dt.getFullYear()}-${String(dt.getMonth() + 1).padStart(2, "0")}`;
}

function buildSymMap(posRes: PositionsResponse | null): Record<string, string> {
  const symMap: Record<string, string> = {};
  for (const p of posRes?.items ?? []) {
    symMap[p.symbol.toUpperCase()] = p.position_id;
  }
  return symMap;
}

export default function TrendsPage() {
  const { privacyHidden } = useThemePrefs();
  const [section, setSection] = useState<"net_worth" | "investment" | "expense">("net_worth");
  const [invQuery, setInvQuery] = useState<InvestmentDateQuery>(() => ({
    preset: "all",
    startDate: "",
    endDate: "",
    month: localMonthStr(),
  }));

  const [netWorthData, setNetWorthData] = useState<DashboardTrendsResponse | null>(() =>
    getCached<DashboardTrendsResponse>(ALL_STATS_KEY),
  );
  const [invData, setInvData] = useState<DashboardTrendsResponse | null>(() =>
    getCached<DashboardTrendsResponse>(ALL_STATS_KEY),
  );
  const [positionsSummary, setPositionsSummary] = useState<PositionsSummaryOut | null>(
    () => getCached<PositionsResponse>(POSITIONS_META_CACHE_KEY)?.summary ?? null,
  );
  const [selectedDate, setSelectedDate] = useState<string | null>(() => {
    const cached = getCached<DashboardTrendsResponse>(ALL_STATS_KEY);
    if (cached?.latest_settled_date) return cached.latest_settled_date;
    const pts = cached?.points ?? [];
    return pts.length > 0 ? pts[pts.length - 1].date : null;
  });
  const [symbolToPosId, setSymbolToPosId] = useState<Record<string, string>>(() =>
    buildSymMap(getCached<PositionsResponse>(POSITIONS_META_CACHE_KEY)),
  );
  const [detailPositionId, setDetailPositionId] = useState<string | null>(null);
  const [loading, setLoading] = useState(() => !getCached<DashboardTrendsResponse>(ALL_STATS_KEY));
  const [refreshing, setRefreshing] = useState(false);
  const [backfilling, setBackfilling] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const panelRef = useRef<HTMLDivElement | null>(null);

  const loadPositionsMeta = useCallback(async (forceRefresh = false) => {
    const cachedPos = getCached<PositionsResponse>(POSITIONS_META_CACHE_KEY);
    if (cachedPos && !forceRefresh) {
      setPositionsSummary(cachedPos.summary);
      setSymbolToPosId(buildSymMap(cachedPos));
    }
    try {
      const posRes = await fetchPositions({ includeClosed: false, forceRefresh });
      setPositionsSummary(posRes.summary);
      setSymbolToPosId(buildSymMap(posRes));
      setCached(POSITIONS_META_CACHE_KEY, posRes);
      reportMarketHealthFromMeta(posRes);
      if (forceRefresh && posRes.refresh_timed_out) {
        toast.warning("部分行情源超时，已保留本地缓存");
      }
    } catch (err: unknown) {
      if (err instanceof ApiError && err.status === 401) return;
      if (isNetworkError(err)) {
        reportMarketHealth({ status: "offline", message: err.message });
        if (forceRefresh) toast.warning("网络不可达，当前展示本地缓存");
      }
    }
  }, []);

  const loadNetWorthAll = useCallback(async () => {
    try {
      const res = await fetchInvestmentStats({ range: "all" });
      setNetWorthData(res);
      setCached(ALL_STATS_KEY, res);
    } catch {
      // 保留现有缓存快照，避免后台静默拉取失败导致视图闪空
    }
  }, []);

  const loadInvestmentStats = useCallback(
    async (query: InvestmentDateQuery, forceRefreshPositions = false) => {
      const isAll = query.preset === "all" || (!query.startDate && !query.endDate);
      const key = isAll
        ? ALL_STATS_KEY
        : `dashboard:investment-stats:${query.startDate}:${query.endDate}`;
      const cached = getCached<DashboardTrendsResponse>(key);
      if (cached) {
        setInvData(cached);
        if (isAll) setNetWorthData(cached);
        const pts = cached.points ?? [];
        setSelectedDate(
          cached.latest_settled_date ?? (pts.length > 0 ? pts[pts.length - 1].date : null),
        );
        setLoading(false);
      } else {
        setLoading(true);
      }
      if (forceRefreshPositions) {
        setRefreshing(true);
        beginGlobalRefreshActivity();
      }
      setError(null);

      void loadPositionsMeta(forceRefreshPositions);
      if (!isAll) void loadNetWorthAll();

      try {
        const res = await fetchInvestmentStats(
          isAll
            ? { range: "all" }
            : { start_date: query.startDate, end_date: query.endDate },
        );
        setInvData(res);
        setCached(key, res);
        if (isAll) setNetWorthData(res);
        const pts = res.points ?? [];
        setSelectedDate(
          res.latest_settled_date ?? (pts.length > 0 ? pts[pts.length - 1].date : null),
        );
        if (forceRefreshPositions) {
          animateRefreshSettle(panelRef.current);
          toast.success("统计数据已刷新");
        }
      } catch (err: unknown) {
        if (isNetworkError(err) && cached) return;
        const msg =
          err instanceof ApiError && err.status === 401
            ? "请先登录后查看统计。"
            : err instanceof ApiError
              ? err.message
              : isNetworkError(err)
                ? err.message
                : "加载投资统计失败";
        setError(msg);
      } finally {
        setLoading(false);
        if (forceRefreshPositions) {
          setRefreshing(false);
          endGlobalRefreshActivity();
        }
      }
    },
    [loadPositionsMeta, loadNetWorthAll],
  );

  useEffect(() => {
    void loadInvestmentStats(invQuery, false);
  }, [loadInvestmentStats, invQuery]);

  useEffect(() => {
    const onDataChanged = () => void loadInvestmentStats(invQuery, false);
    const onGlobalRefresh = () => void loadInvestmentStats(invQuery, true);
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    window.addEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    return () => {
      window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
      window.removeEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    };
  }, [loadInvestmentStats, invQuery]);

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
      if (res.nav_bars_upserted === 0) {
        toast.info(
          `未能拉取新净值（可能网络受限或已最新），已按本地净值重算 ${res.snapshots_recalculated} 天快照`,
        );
      } else {
        toast.success(
          `已重算 ${res.snapshots_recalculated} 天历史快照（同步多市场行情 ${res.nav_bars_upserted} 条）`,
        );
      }
      await loadInvestmentStats(invQuery, false);
    } catch (err: unknown) {
      const msg =
        err instanceof ApiError || isNetworkError(err) ? err.message : "回补历史行情与快照失败";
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
            description="总资产日历、投资收益与日常收支分视角查看，右上角切换"
          />
        </div>

        <div className="sticky top-[68px] z-20 shrink-0 self-start">
          <div className="rounded-[var(--radius)] bg-background/85 p-1 backdrop-blur-md">
            <SegmentedControl
              ariaLabel="切换统计模块"
              value={section}
              onChange={setSection}
              options={[
                { value: "net_worth", label: "总资产" },
                { value: "investment", label: "投资统计" },
                { value: "expense", label: "收支统计" },
              ]}
            />
          </div>
        </div>
      </div>

      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

      <div
        ref={panelRef}
        className={`transition-opacity duration-200 ${refreshing && !loading ? "opacity-80" : "opacity-100"}`}
      >
        {section === "net_worth" ? (
          <NetWorthCalendarPanel
            data={netWorthData}
            loading={loading}
            selectedDate={selectedDate}
            onSelectDate={setSelectedDate}
            onOpenPositionDetail={(pid) => setDetailPositionId(pid)}
            symbolToPositionId={symbolToPosId}
            privacyHidden={privacyHidden}
          />
        ) : section === "investment" ? (
          <InvestmentStatsPanel
            data={invData}
            positionsSummary={positionsSummary}
            loading={loading}
            backfilling={backfilling}
            onBackfill30d={() => void handleBackfill30d()}
            onRefresh={() => void loadInvestmentStats(invQuery, true)}
            dateQuery={invQuery}
            onDateQueryChange={setInvQuery}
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
