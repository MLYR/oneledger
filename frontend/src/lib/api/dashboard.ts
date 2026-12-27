// 总览看板、资产走势、消费统计与快照回补 API 封装（类型直接派生自 openapi schema.d.ts）。
import { authedFetch } from "./auth";
import type { components } from "./schema";

export type TrendRange = components["schemas"]["DashboardTrendsResponse"]["range"];
export type DashboardTodayResponse = components["schemas"]["DashboardTodayResponse"];
export type DashboardTrendsResponse = components["schemas"]["DashboardTrendsResponse"];
export type DashboardExpensesResponse = components["schemas"]["DashboardExpensesResponse"];
export type MiniTrendPoint = components["schemas"]["MiniTrendPoint"];
export type DailyHoldingPnlItem = components["schemas"]["DailyHoldingPnlItem"];
export type TrendPointOut = components["schemas"]["TrendPointOut"];
export type MonthlyCompareItem = components["schemas"]["MonthlyCompareItem"];
export type InvestmentPeriodAnalytics = components["schemas"]["InvestmentPeriodAnalytics"];
export type PeriodSummaryItem = components["schemas"]["PeriodSummaryItem"];
export type HoldingCumulativeAttributionItem =
  components["schemas"]["HoldingCumulativeAttributionItem"];
export type CategoryExpenseItem = components["schemas"]["CategoryExpenseItem"];
export type SubCategoryExpenseItem = components["schemas"]["SubCategoryExpenseItem"];
export type AccountExpenseItem = components["schemas"]["AccountExpenseItem"];
export type ExpenseHabitInsights = components["schemas"]["ExpenseHabitInsights"];
export type DailyExpensePoint = components["schemas"]["DailyExpensePoint"];
export type MonthlyExpenseSummaryItem = components["schemas"]["MonthlyExpenseSummaryItem"];
export type MonthPulseSummary = components["schemas"]["MonthPulseSummary"];
export type AccountSnapshotItem = components["schemas"]["AccountSnapshotItem"];
export type RecentTxItem = components["schemas"]["RecentTxItem"];
export type UpcomingRecurringItem = components["schemas"]["UpcomingRecurringItem"];
export type BudgetOut = components["schemas"]["BudgetOut"];
export type BudgetUpsert = components["schemas"]["BudgetUpsert"];
export type SnapshotBackfillRequest = components["schemas"]["SnapshotBackfillRequest"];
export type SnapshotBackfillResponse = components["schemas"]["SnapshotBackfillResponse"];

export function fetchDashboardToday(forceRefresh = false): Promise<DashboardTodayResponse> {
  const qs = forceRefresh ? "?force_refresh=true" : "";
  return authedFetch<DashboardTodayResponse>(`/dashboard/today${qs}`);
}

export function fetchDashboardTrends(range: TrendRange = "30d"): Promise<DashboardTrendsResponse> {
  return authedFetch<DashboardTrendsResponse>(`/dashboard/trends?range=${range}`);
}

export function fetchInvestmentStats(
  opts: TrendRange | { range?: TrendRange; start_date?: string; end_date?: string } = "all",
): Promise<DashboardTrendsResponse> {
  const sp = new URLSearchParams();
  if (typeof opts === "string") {
    sp.set("range", opts);
  } else {
    if (opts.range) sp.set("range", opts.range);
    if (opts.start_date) sp.set("start_date", opts.start_date);
    if (opts.end_date) sp.set("end_date", opts.end_date);
  }
  const qs = sp.toString();
  return authedFetch<DashboardTrendsResponse>(
    qs ? `/dashboard/investment-stats?${qs}` : "/dashboard/investment-stats",
  );
}

export function fetchDashboardExpenses(
  opts?: string | { month?: string; start_date?: string; end_date?: string },
): Promise<DashboardExpensesResponse> {
  const sp = new URLSearchParams();
  if (typeof opts === "string") {
    if (opts) sp.set("month", opts);
  } else if (opts) {
    if (opts.month) sp.set("month", opts.month);
    if (opts.start_date) sp.set("start_date", opts.start_date);
    if (opts.end_date) sp.set("end_date", opts.end_date);
  }
  const qs = sp.toString();
  return authedFetch<DashboardExpensesResponse>(
    qs ? `/dashboard/expenses?${qs}` : "/dashboard/expenses",
  );
}

export function backfillSnapshots(
  payload: SnapshotBackfillRequest,
): Promise<SnapshotBackfillResponse> {
  return authedFetch<SnapshotBackfillResponse>("/admin/snapshots/backfill", {
    method: "POST",
    body: JSON.stringify(payload),
    timeoutMs: 30_000, // 历史日快照回补耗时较长，放宽超时至 30s
  });
}

export function upsertBudget(payload: BudgetUpsert): Promise<BudgetOut> {
  return authedFetch<BudgetOut>("/budgets", {
    method: "PUT",
    body: JSON.stringify(payload),
  });
}
