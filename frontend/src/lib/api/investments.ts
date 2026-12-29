// 投资持仓、单标的详情及投资交易事件（建档/买卖/分红/拆合股等）API 封装。
import { authedFetch } from "./auth";
import type { components } from "./schema";

export type InvestmentEventType = components["schemas"]["InvestmentTxCreate"]["event_type"];
export type InvestmentTxCreate = components["schemas"]["InvestmentTxCreate"];
export type InvestmentTxUpdate = components["schemas"]["InvestmentTxUpdate"];
export type InvestmentTxOut = components["schemas"]["InvestmentTxOut"];
export type InvestmentTxListResponse = components["schemas"]["InvestmentTxListResponse"];
export type PositionClassSlice = components["schemas"]["PositionClassSlice"];
export type PositionItemOut = components["schemas"]["PositionItemOut"];
export type PositionsSummaryOut = components["schemas"]["PositionsSummaryOut"];
export type PositionsResponse = components["schemas"]["PositionsResponse"];
export type PositionPricePoint = components["schemas"]["PositionPricePoint"];
export type PositionDailyPnlPoint = components["schemas"]["PositionDailyPnlPoint"];
export type PositionDetailMetrics = components["schemas"]["PositionDetailMetrics"];
export type PositionRoundOut = components["schemas"]["PositionRoundOut"];
export type PositionDetailResponse = components["schemas"]["PositionDetailResponse"];
export type PositionMoveAccountRequest = components["schemas"]["PositionMoveAccountRequest"];
export type PositionMoveAccountResponse = components["schemas"]["PositionMoveAccountResponse"];
export type PositionDeleteResponse = components["schemas"]["PositionDeleteResponse"];

export function fetchPositions(options?: {
  includeClosed?: boolean;
  forceRefresh?: boolean;
}): Promise<PositionsResponse> {
  const params = new URLSearchParams();
  if (options?.includeClosed) params.set("include_closed", "true");
  if (options?.forceRefresh) params.set("force_refresh", "true");
  const qs = params.toString();
  return authedFetch<PositionsResponse>(qs ? `/positions?${qs}` : "/positions");
}

export function fetchPositionDetail(
  positionId: string,
  options?: { forceRefresh?: boolean },
): Promise<PositionDetailResponse> {
  const qs = options?.forceRefresh ? "?force_refresh=true" : "";
  return authedFetch<PositionDetailResponse>(`/positions/${positionId}/detail${qs}`);
}

export function fetchInvestmentTransactions(options?: {
  accountId?: string;
  assetId?: string;
  eventType?: InvestmentEventType;
  page?: number;
  pageSize?: number;
}): Promise<InvestmentTxListResponse> {
  const params = new URLSearchParams();
  if (options?.accountId) params.set("account_id", options.accountId);
  if (options?.assetId) params.set("asset_id", options.assetId);
  if (options?.eventType) params.set("event_type", options.eventType);
  if (options?.page) params.set("page", String(options.page));
  if (options?.pageSize) params.set("page_size", String(options.pageSize));
  const qs = params.toString();
  return authedFetch<InvestmentTxListResponse>(
    qs ? `/investments/transactions?${qs}` : "/investments/transactions",
  );
}

export function createInvestmentTransaction(
  payload: InvestmentTxCreate,
  idempotencyKey?: string,
): Promise<InvestmentTxOut> {
  return authedFetch<InvestmentTxOut>("/investments/transactions", {
    method: "POST",
    body: JSON.stringify(payload),
    idempotencyKey,
  });
}

export function updateInvestmentTransaction(
  txId: string,
  payload: InvestmentTxUpdate,
): Promise<InvestmentTxOut> {
  return authedFetch<InvestmentTxOut>(`/investments/transactions/${txId}`, {
    method: "PATCH",
    body: JSON.stringify(payload),
  });
}

export function deleteInvestmentTransaction(txId: string): Promise<void> {
  return authedFetch<void>(`/investments/transactions/${txId}`, {
    method: "DELETE",
  });
}

export function movePositionAccount(
  positionId: string,
  payload: PositionMoveAccountRequest,
): Promise<PositionMoveAccountResponse> {
  return authedFetch<PositionMoveAccountResponse>(`/positions/${positionId}/move-account`, {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export function deletePosition(positionId: string): Promise<PositionDeleteResponse> {
  return authedFetch<PositionDeleteResponse>(`/positions/${positionId}`, {
    method: "DELETE",
  });
}
