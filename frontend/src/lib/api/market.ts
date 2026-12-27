// 标的搜索、跨市场实时行情、外汇汇率与 QDII 估值配置 API 封装。
import { authedFetch } from "./auth";
import type { components } from "./schema";

export type AssetClass = components["schemas"]["QuoteItemOut"]["asset_class"];
export type AssetSearchItem = components["schemas"]["AssetSearchItem"];
export type AssetSearchResponse = components["schemas"]["AssetSearchResponse"];
export type QuoteItemOut = components["schemas"]["QuoteItemOut"];
export type LiveQuotesResponse = components["schemas"]["LiveQuotesResponse"];
export type FxRateOut = components["schemas"]["FxRateOut"];
export type QdiiPresetItem = components["schemas"]["QdiiPresetItem"];
export type QdiiHoldingQuoteOut = components["schemas"]["QdiiHoldingQuoteOut"];
export type QdiiHoldingItemOutput = QdiiHoldingQuoteOut;
export type QdiiValuationConfigOut = components["schemas"]["QdiiValuationConfigOut"];
export type QdiiValuationConfigUpdate = components["schemas"]["QdiiValuationConfigUpdate"];
export type QdiiBackfillResponse = components["schemas"]["QdiiBackfillResponse"];

export function searchAssets(
  q: string,
  assetClass?: AssetClass,
): Promise<AssetSearchResponse> {
  const params = new URLSearchParams({ q });
  if (assetClass) params.set("asset_class", assetClass);
  return authedFetch<AssetSearchResponse>(`/assets/search?${params.toString()}`);
}

export function fetchLiveQuotes(options?: {
  assetClass?: AssetClass;
  symbols?: string[];
  forceRefresh?: boolean;
}): Promise<LiveQuotesResponse> {
  const params = new URLSearchParams();
  if (options?.assetClass) params.set("asset_class", options.assetClass);
  if (options?.symbols && options.symbols.length > 0) {
    params.set("symbols", options.symbols.join(","));
  }
  if (options?.forceRefresh) params.set("force_refresh", "true");
  const qs = params.toString();
  return authedFetch<LiveQuotesResponse>(qs ? `/quotes/live?${qs}` : "/quotes/live");
}

export function fetchFxRate(
  base = "USD",
  quote = "CNY",
  forceRefresh = false,
): Promise<FxRateOut> {
  const params = new URLSearchParams({ base, quote });
  if (forceRefresh) params.set("force_refresh", "true");
  return authedFetch<FxRateOut>(`/fx/rates?${params.toString()}`);
}

export function fetchQdiiConfig(
  assetId: string,
  forceRefresh = false,
): Promise<QdiiValuationConfigOut> {
  const qs = forceRefresh ? "?force_refresh=true" : "";
  return authedFetch<QdiiValuationConfigOut>(`/assets/${assetId}/qdii-config${qs}`);
}

export function updateQdiiConfig(
  assetId: string,
  payload: QdiiValuationConfigUpdate,
): Promise<QdiiValuationConfigOut> {
  return authedFetch<QdiiValuationConfigOut>(`/assets/${assetId}/qdii-config`, {
    method: "PUT",
    body: JSON.stringify(payload),
  });
}

export function refreshQdiiTop10(assetId: string): Promise<QdiiValuationConfigOut> {
  return authedFetch<QdiiValuationConfigOut>(`/assets/${assetId}/qdii-config/refresh-top10`, {
    method: "POST",
  });
}

export function triggerQdiiBackfill(days = 5): Promise<QdiiBackfillResponse> {
  return authedFetch<QdiiBackfillResponse>(`/assets/qdii/backfill?days=${days}`, {
    method: "POST",
  });
}
