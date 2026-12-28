"use client";
// 顶栏未读错误徽标、前端轻量请求/路由观测与全局异常监听 Hook。

import { useEffect, useRef, useState } from "react";
import { usePathname } from "next/navigation";
import { setApiFetchObserver } from "@/lib/api/client";
import { getSystemLogsSummary, SYSTEM_LOGS_UPDATED_EVENT } from "@/lib/api/logs";
import {
  installGlobalWebErrorHandlers,
  recordWebHttpLog,
  recordWebRouteChange,
} from "@/lib/client-logger";

export function useSystemLogsBadge(enabled: boolean): number {
  const pathname = usePathname();
  const prevPathRef = useRef<string | null>(null);
  const [unreadErrors, setUnreadErrors] = useState(0);

  useEffect(() => {
    if (!enabled) {
      prevPathRef.current = null;
      return;
    }
    recordWebRouteChange(prevPathRef.current, pathname);
    prevPathRef.current = pathname;
  }, [enabled, pathname]);

  useEffect(() => {
    if (!enabled) {
      setApiFetchObserver(null);
      return;
    }

    setApiFetchObserver(recordWebHttpLog);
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
      setApiFetchObserver(null);
      cleanupHandlers();
      window.clearInterval(timer);
      window.removeEventListener(SYSTEM_LOGS_UPDATED_EVENT, refreshCount);
    };
  }, [enabled]);

  return enabled ? unreadErrors : 0;
}
