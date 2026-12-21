"use client";

import { useGlobalRefreshActivity } from "@/lib/market-status";

export function RefreshProgressBar() {
  const active = useGlobalRefreshActivity();

  return (
    <div
      aria-hidden="true"
      className="ol-refresh-bar"
      style={{ opacity: active ? 1 : 0 }}
    >
      <div className="ol-refresh-bar-runner" />
    </div>
  );
}
