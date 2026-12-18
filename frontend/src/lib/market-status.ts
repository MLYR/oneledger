"use client";

import { useEffect, useState } from "react";

export type MarketHealthStatus = "idle" | "live" | "stale" | "error";

export interface MarketHealthSnapshot {
  status: MarketHealthStatus;
  updatedAt: Date | null;
  staleCount: number;
  message?: string;
}

const MARKET_HEALTH_EVENT = "oneledger:market-health";
export const GLOBAL_REFRESH_EVENT = "oneledger:global-refresh";

let latestSnapshot: MarketHealthSnapshot = {
  status: "idle",
  updatedAt: null,
  staleCount: 0,
};

export function reportMarketHealth(next: {
  status: MarketHealthStatus;
  staleCount?: number;
  message?: string;
  updatedAt?: Date;
}): void {
  latestSnapshot = {
    status: next.status,
    updatedAt: next.updatedAt ?? new Date(),
    staleCount: next.staleCount ?? 0,
    message: next.message,
  };
  if (typeof window !== "undefined") {
    window.dispatchEvent(
      new CustomEvent<MarketHealthSnapshot>(MARKET_HEALTH_EVENT, { detail: latestSnapshot }),
    );
  }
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
