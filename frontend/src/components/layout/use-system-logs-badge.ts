"use client";
// 顶栏未读错误徽标与全局前端异常监听 Hook：登录后拉取近 24h 未读错误数并订阅已读事件。

import { useEffect, useState } from "react";
import { getSystemLogsSummary, SYSTEM_LOGS_UPDATED_EVENT } from "@/lib/api/logs";
import { installGlobalWebErrorHandlers } from "@/lib/client-logger";

export function useSystemLogsBadge(enabled: boolean): number {
  const [unreadErrors, setUnreadErrors] = useState(0);

  useEffect(() => {
    if (!enabled) {
      return;
    }

    const cleanupHandlers = installGlobalWebErrorHandlers();
    let cancelled = false;

    const refreshCount = () => {
      void getSystemLogsSummary()
        .then((res) => {
          if (!cancelled) setUnreadErrors(res.unread_errors_24h);
        })
        .catch(() => {
          // 离线或权限刷新中静默保持原状态，不阻断页面交互。
        });
    };

    refreshCount();
    const timer = window.setInterval(refreshCount, 120_000);
    window.addEventListener(SYSTEM_LOGS_UPDATED_EVENT, refreshCount);
    return () => {
      cancelled = true;
      cleanupHandlers();
      window.clearInterval(timer);
      window.removeEventListener(SYSTEM_LOGS_UPDATED_EVENT, refreshCount);
    };
  }, [enabled]);

  return enabled ? unreadErrors : 0;
}
