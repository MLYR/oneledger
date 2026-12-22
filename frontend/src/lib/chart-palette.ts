/**
 * Single Source of Truth (SSOT) chart palette mapped to semantic CSS variables.
 * Keeps every chart in the app harmonized and free of collisions with PnL red/green.
 */

export const CHART_SERIES_COLORS = [
  "var(--chart-1)",
  "var(--chart-2)",
  "var(--chart-3)",
  "var(--chart-4)",
  "var(--chart-5)",
  "var(--chart-6)",
] as const;

export const ASSET_STRUCTURE_COLORS = {
  netWorth: "var(--chart-1)",
  invest: "var(--chart-2)",
  cash: "var(--chart-3)",
  liability: "var(--warning)",
} as const;

export const ASSET_CLASS_ORDER = [
  "CN_STOCK",
  "CN_QDII",
  "CN_FUND",
  "US_STOCK",
  "HK_STOCK",
  "CRYPTO",
  "CRYPTO_FUTURES",
] as const;

export type KnownAssetClass = (typeof ASSET_CLASS_ORDER)[number];

export const ASSET_CLASS_PALETTE: Record<KnownAssetClass, { label: string; color: string }> = {
  CN_STOCK: { label: "A股", color: "var(--chart-1)" },
  CN_QDII: { label: "QDII基金", color: "var(--chart-2)" },
  CN_FUND: { label: "公募基金", color: "var(--chart-3)" },
  US_STOCK: { label: "美股", color: "var(--chart-4)" },
  HK_STOCK: { label: "港股", color: "var(--chart-5)" },
  CRYPTO: { label: "加密货币", color: "var(--income)" },
  CRYPTO_FUTURES: { label: "加密合约", color: "var(--chart-6)" },
};

export function normalizeAssetClass(raw?: string | null, fallbackCategory?: string): KnownAssetClass {
  const up = (raw ?? "").toUpperCase();
  if (up === "CN_STOCK" || up === "CN_ETF") return "CN_STOCK";
  if (up === "CN_QDII") return "CN_QDII";
  if (up === "CN_FUND") return "CN_FUND";
  if (up === "US_STOCK") return "US_STOCK";
  if (up === "HK_STOCK") return "HK_STOCK";
  if (up === "CRYPTO") return "CRYPTO";
  if (up === "CRYPTO_FUTURES") return "CRYPTO_FUTURES";
  return fallbackCategory === "fund" ? "CN_QDII" : "CN_STOCK";
}

export function getAssetClassColor(raw?: string | null, fallbackCategory?: string): string {
  return ASSET_CLASS_PALETTE[normalizeAssetClass(raw, fallbackCategory)].color;
}
