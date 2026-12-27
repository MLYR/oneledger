"use client";
// 全局行情健康状态与刷新进度事件总线：解耦数据请求层与顶栏状态指示器。

import { useEffect, useState } from "react";

export type MarketHealthStatus = "idle" | "live" | "stale" | "offline" | "manual_only" | "error";

export interface MarketHealthSnapshot {
  status: MarketHealthStatus;
  updatedAt: Date | null;
  staleCount: number;
  message?: string;
}

export interface QuoteCacheMetaInput {
  quote_cache_status?: string | null;
  stale_quote_count?: number | null;
  quotes_updated_at?: string | null;
  market_refresh_mode?: string | null;
  refresh_timed_out?: boolean | null;
}

const MARKET_HEALTH_EVENT = "oneledger:market-health";
const REFRESH_ACTIVITY_EVENT = "oneledger:refresh-activity";
export const GLOBAL_REFRESH_EVENT = "oneledger:global-refresh";

// 使用模块级计数器 + CustomEvent，支持多个并发请求共享同一条顶部刷新进度条
let activeRefreshCount = 0;

export function beginGlobalRefreshActivity(): void {
  activeRefreshCount += 1;
  if (typeof window !== "undefined") {
    window.dispatchEvent(new CustomEvent<boolean>(REFRESH_ACTIVITY_EVENT, { detail: true }));
  }
}

export function endGlobalRefreshActivity(): void {
  activeRefreshCount = Math.max(0, activeRefreshCount - 1);
  if (typeof window !== "undefined") {
    window.dispatchEvent(
      new CustomEvent<boolean>(REFRESH_ACTIVITY_EVENT, { detail: activeRefreshCount > 0 }),
    );
  }
}

export function useGlobalRefreshActivity(): boolean {
  const [active, setActive] = useState(() => activeRefreshCount > 0);
  useEffect(() => {
    setActive(activeRefreshCount > 0);
    const onChange = (e: Event) => {
      const custom = e as CustomEvent<boolean>;
      setActive(Boolean(custom.detail));
    };
    window.addEventListener(REFRESH_ACTIVITY_EVENT, onChange);
    return () => window.removeEventListener(REFRESH_ACTIVITY_EVENT, onChange);
  }, []);
  return active;
}

let latestSnapshot: MarketHealthSnapshot = {
  status: "idle",
  updatedAt: null,
  staleCount: 0,
};

export function reportMarketHealth(next: {
  status: MarketHealthStatus;
  staleCount?: number;
  message?: string;
  updatedAt?: Date | null;
}): void {
  latestSnapshot = {
    status: next.status,
    updatedAt: next.updatedAt === undefined ? latestSnapshot.updatedAt : next.updatedAt,
    staleCount: next.staleCount ?? 0,
    message: next.message,
  };
  if (typeof window !== "undefined") {
    window.dispatchEvent(
      new CustomEvent<MarketHealthSnapshot>(MARKET_HEALTH_EVENT, { detail: latestSnapshot }),
    );
  }
}

export function reportMarketHealthFromMeta(meta: QuoteCacheMetaInput): void {
  const rawStatus = meta.quote_cache_status;
  const staleCnt = meta.stale_quote_count ?? 0;
  const parsedDate = meta.quotes_updated_at ? new Date(meta.quotes_updated_at) : null;
  const updatedAt = parsedDate && !Number.isNaN(parsedDate.getTime()) ? parsedDate : null;

  let status: MarketHealthStatus = "live";
  let message: string | undefined;

  if (rawStatus === "manual_only" || meta.market_refresh_mode === "manual_only") {
    status = "manual_only";
    message = "仅手动刷新（离线模式），当前使用本地缓存";
  } else if (rawStatus === "offline") {
    status = "offline";
    message = "行情源暂不可达，当前展示本地缓存";
  } else if (meta.refresh_timed_out || rawStatus === "stale" || staleCnt > 0) {
    status = "stale";
    message = meta.refresh_timed_out
      ? "部分行情刷新超时，已保留本地缓存"
      : staleCnt > 0
        ? `${staleCnt} 只标的使用本地缓存行情`
        : "部分行情使用本地缓存";
  }

  reportMarketHealth({
    status,
    staleCount: staleCnt,
    updatedAt,
    message,
  });
}

export function triggerGlobalRefresh(): void {
  if (typeof window !== "undefined") {
    window.dispatchEvent(new CustomEvent(GLOBAL_REFRESH_EVENT));
  }
}

export function useMarketHealth(): MarketHealthSnapshot {
  const [snap, setSnap] = useState<MarketHealthSnapshot>(() => latestSnapshot);

  useEffect(() => {
    setSnap(latestSnapshot);
    const onUpdate = (e: Event) => {
      const custom = e as CustomEvent<MarketHealthSnapshot>;
      if (custom.detail) setSnap(custom.detail);
    };
    window.addEventListener(MARKET_HEALTH_EVENT, onUpdate);
    return () => window.removeEventListener(MARKET_HEALTH_EVENT, onUpdate);
  }, []);

  return snap;
}
