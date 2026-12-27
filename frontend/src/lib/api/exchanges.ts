// 交易所只读 API 连接管理、账户同步及合约仓位/历史成交/资金流水查询封装。
import { authedFetch } from "./auth";
import type { components } from "./schema";

export type ExchangeAccountMode = components["schemas"]["ExchangeConnectionCreate"]["account_mode"];
export type ExchangeConnectionCreate = components["schemas"]["ExchangeConnectionCreate"];
export type ExchangeConnectionUpdate = components["schemas"]["ExchangeConnectionUpdate"];
export type ExchangeConnectionOut = components["schemas"]["ExchangeConnectionOut"];
export type ExchangeTestCredentialsRequest = components["schemas"]["ExchangeTestCredentialsRequest"];
export type ExchangeTestResponse = components["schemas"]["ExchangeTestResponse"];
export type ExchangeSyncResponse = components["schemas"]["ExchangeSyncResponse"];
export type PmCollateralBalanceOut = components["schemas"]["PmCollateralBalanceOut"];
export type FuturesPositionOut = components["schemas"]["FuturesPositionOut"];
export type ExchangeFuturesConnectionSummary = components["schemas"]["ExchangeFuturesConnectionSummary"];
export type ExchangeFuturesOverviewResponse = components["schemas"]["ExchangeFuturesOverviewResponse"];
export type FuturesTradeOut = components["schemas"]["FuturesTradeOut"];
export type FuturesTradePageOut = components["schemas"]["FuturesTradePageOut"];
export type FuturesIncomeOut = components["schemas"]["FuturesIncomeOut"];
export type FuturesIncomePageOut = components["schemas"]["FuturesIncomePageOut"];

export function listExchangeConnections(): Promise<ExchangeConnectionOut[]> {
  return authedFetch<ExchangeConnectionOut[]>("/exchanges/connections");
}

export function createExchangeConnection(
  payload: ExchangeConnectionCreate,
): Promise<ExchangeConnectionOut> {
  return authedFetch<ExchangeConnectionOut>("/exchanges/connections", {
    method: "POST",
    body: JSON.stringify(payload),
    timeoutMs: 30_000, // 建连时后端需经代理验证交易所凭证，放宽至 30s
  });
}

export function updateExchangeConnection(
  connectionId: string,
  payload: ExchangeConnectionUpdate,
): Promise<ExchangeConnectionOut> {
  return authedFetch<ExchangeConnectionOut>(`/exchanges/connections/${connectionId}`, {
    method: "PATCH",
    body: JSON.stringify(payload),
  });
}

export function deleteExchangeConnection(connectionId: string): Promise<void> {
  return authedFetch<void>(`/exchanges/connections/${connectionId}`, {
    method: "DELETE",
  });
}

export function testExchangeCredentials(
  payload: ExchangeTestCredentialsRequest,
): Promise<ExchangeTestResponse> {
  return authedFetch<ExchangeTestResponse>("/exchanges/connections/test-credentials", {
    method: "POST",
    body: JSON.stringify(payload),
    timeoutMs: 30_000,
  });
}

export function testExchangeConnection(connectionId: string): Promise<ExchangeTestResponse> {
  return authedFetch<ExchangeTestResponse>(`/exchanges/connections/${connectionId}/test`, {
    method: "POST",
    timeoutMs: 30_000,
  });
}

export function syncExchangeConnection(connectionId: string): Promise<ExchangeSyncResponse> {
  return authedFetch<ExchangeSyncResponse>(`/exchanges/connections/${connectionId}/sync`, {
    method: "POST",
    timeoutMs: 45_000, // 全量同步含现货、统一账户及合约历史回拉，放宽至 45s
  });
}

export function syncAllExchanges(): Promise<ExchangeSyncResponse[]> {
  return authedFetch<ExchangeSyncResponse[]>("/exchanges/sync-all", {
    method: "POST",
    timeoutMs: 45_000,
  });
}

export function fetchExchangeFutures(): Promise<ExchangeFuturesOverviewResponse> {
  return authedFetch<ExchangeFuturesOverviewResponse>("/exchanges/futures");
}

export interface FuturesHistoryQuery {
  connectionId?: string;
  symbol?: string;
  side?: string;
  incomeType?: string;
  startDate?: string;
  endDate?: string;
  page?: number;
  pageSize?: number;
}

export function fetchFuturesTrades(query: FuturesHistoryQuery = {}): Promise<FuturesTradePageOut> {
  const params = new URLSearchParams();
  if (query.connectionId) params.set("connection_id", query.connectionId);
  if (query.symbol) params.set("symbol", query.symbol);
  if (query.side) params.set("side", query.side);
  if (query.startDate) params.set("start_date", query.startDate);
  if (query.endDate) params.set("end_date", query.endDate);
  if (query.page) params.set("page", String(query.page));
  if (query.pageSize) params.set("page_size", String(query.pageSize));
  const qs = params.toString();
  return authedFetch<FuturesTradePageOut>(qs ? `/exchanges/futures/trades?${qs}` : "/exchanges/futures/trades");
}

export function fetchFuturesIncomes(query: FuturesHistoryQuery = {}): Promise<FuturesIncomePageOut> {
  const params = new URLSearchParams();
  if (query.connectionId) params.set("connection_id", query.connectionId);
  if (query.symbol) params.set("symbol", query.symbol);
  if (query.incomeType) params.set("income_type", query.incomeType);
  if (query.startDate) params.set("start_date", query.startDate);
  if (query.endDate) params.set("end_date", query.endDate);
  if (query.page) params.set("page", String(query.page));
  if (query.pageSize) params.set("page_size", String(query.pageSize));
  const qs = params.toString();
  return authedFetch<FuturesIncomePageOut>(qs ? `/exchanges/futures/incomes?${qs}` : "/exchanges/futures/incomes");
}
