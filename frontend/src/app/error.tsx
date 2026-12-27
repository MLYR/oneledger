"use client";
// 全局错误边界：捕获未处理渲染异常并提供重试与返回总览入口。

import Link from "next/link";
import { useEffect } from "react";
import { AlertTriangle, Home, RefreshCw } from "lucide-react";

export default function GlobalError({
  error,
  reset,
}: {
  error: Error & { digest?: string };
  reset: () => void;
}) {
  useEffect(() => {
    console.error("[OneLedger ErrorBoundary]", error);
  }, [error]);

  return (
    <main className="mx-auto flex min-h-[60vh] max-w-[540px] items-center justify-center px-6 py-12">
      <section className="ol-surface-card w-full space-y-4 p-6 text-center">
        <div className="mx-auto flex h-11 w-11 items-center justify-center rounded-[var(--radius)] border border-danger-border bg-danger-soft text-danger">
          <AlertTriangle className="h-5 w-5" aria-hidden="true" />
        </div>
        <div className="space-y-1.5">
          <h1 className="text-lg font-bold text-foreground">页面渲染遇到异常</h1>
          <p className="text-xs leading-relaxed text-muted-foreground">
            可能是网络波动或缓存状态过期导致，你的账本与持仓数据均安全保存在服务端。
          </p>
        </div>
        <div className="flex items-center justify-center gap-2.5 pt-1">
          <button type="button" onClick={reset} className="ol-tool-btn-primary">
            <RefreshCw className="h-3.5 w-3.5" aria-hidden="true" />
            <span>重新加载</span>
          </button>
          <Link href="/" className="ol-tool-btn">
            <Home className="h-3.5 w-3.5" aria-hidden="true" />
            <span>返回总览</span>
          </Link>
        </div>
      </section>
    </main>
  );
}
