"use client";

import { formatLocalClockTime } from "@/lib/format";
import { triggerGlobalRefresh, useMarketHealth } from "@/lib/market-status";

export function MarketHealthPill() {
  const marketHealth = useMarketHealth();
  const healthTime = formatLocalClockTime(marketHealth.updatedAt);
  const label =
    marketHealth.status === "error"
      ? "行情异常"
      : marketHealth.status === "stale"
        ? `行情延迟${healthTime ? ` · ${healthTime}` : ""}`
        : marketHealth.status === "live"
          ? `行情在线${healthTime ? ` · ${healthTime}` : ""}`
          : "行情在线";
  const beaconClass =
    marketHealth.status === "error"
      ? "ol-pulse-beacon ol-pulse-beacon-danger"
      : marketHealth.status === "stale"
        ? "ol-pulse-beacon ol-pulse-beacon-warn"
        : "ol-pulse-beacon";

  return (
    <button
      type="button"
      onClick={triggerGlobalRefresh}
      aria-label="刷新当前页面行情与数据"
      className={`inline-flex cursor-pointer items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11.5px] font-medium transition-colors hover:border-accent-border ${
        marketHealth.status === "error"
          ? "border-danger-border bg-danger-soft text-danger"
          : marketHealth.status === "stale"
            ? "border-border bg-surface-subtle text-warning"
            : "border-border bg-surface-subtle text-secondary-foreground"
      }`}
      title={
        marketHealth.message
          ? `${marketHealth.message}（点击立即刷新）`
          : "点击立即刷新当前页面行情与数据"
      }
    >
      <span className={beaconClass} aria-hidden="true" />
      <span className="tabular-nums">{label}</span>
    </button>
  );
}
