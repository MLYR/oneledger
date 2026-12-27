"use client";
// 顶栏底部全局刷新进度条：订阅活跃刷新计数，仅在手动/强制刷新进行中淡入显示。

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
