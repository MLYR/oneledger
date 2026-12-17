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
export type MonthlyExpenseSummaryItem = components["schemas"]["MonthlyExpenseSummaryItem"];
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

export function fetchInvestmentStats(range: TrendRange = "all"): Promise<DashboardTrendsResponse> {
  return authedFetch<DashboardTrendsResponse>(`/dashboard/investment-stats?range=${range}`);
}

export function fetchDashboardExpenses(month?: string): Promise<DashboardExpensesResponse> {
  const qs = month ? `?month=${encodeURIComponent(month)}` : "";
  return authedFetch<DashboardExpensesResponse>(`/dashboard/expenses${qs}`);
}

export function backfillSnapshots(
  payload: SnapshotBackfillRequest,
): Promise<SnapshotBackfillResponse> {
  return authedFetch<SnapshotBackfillResponse>("/admin/snapshots/backfill", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export function upsertBudget(payload: BudgetUpsert): Promise<BudgetOut> {
  return authedFetch<BudgetOut>("/budgets", {
    method: "PUT",
    body: JSON.stringify(payload),
  });
}
