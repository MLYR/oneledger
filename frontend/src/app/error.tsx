"use client";
// 全局错误边界：捕获未处理渲染异常、静默上报诊断日志并提供重试与返回总览入口。

import Link from "next/link";
import { useEffect, useState } from "react";
import { AlertTriangle, Check, Copy, Home, RefreshCw } from "lucide-react";
import { reportWebError } from "@/lib/client-logger";

export default function GlobalError({
  error,
  reset,
}: {
  error: Error & { digest?: string };
  reset: () => void;
}) {
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    console.error("[OneLedger ErrorBoundary]", error);
    reportWebError(error.message || "页面渲染异常", {
      loggerName: "web.error_boundary",
      traceback: error.stack ?? null,
      context: error.digest ? { digest: error.digest } : undefined,
    });
  }, [error]);

  async function copyDigest() {
    const token = error.digest || error.message;
    if (!token) return;
    try {
      await navigator.clipboard.writeText(token);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1500);
    } catch {
      // 忽略剪贴板权限受限
    }
  }

  return (
    <main className="mx-auto flex min-h-[60vh] max-w-[540px] items-center justify-center px-6 py-12">
      <section className="ol-surface-card w-full space-y-4 p-6 text-center">
        <div className="mx-auto flex h-11 w-11 items-center justify-center rounded-[var(--radius)] border border-danger-border bg-danger-soft text-danger">
          <AlertTriangle className="h-5 w-5" aria-hidden="true" />
        </div>
        <div className="space-y-1.5">
          <h1 className="text-lg font-bold text-foreground">页面渲染遇到异常</h1>
          <p className="text-xs leading-relaxed text-muted-foreground">
            可能是网络波动或缓存状态过期导致，你的账本与持仓数据均安全保存在服务端；异常现场已自动记录到系统日志。
          </p>
          {error.digest ? (
            <div className="inline-flex items-center gap-1.5 rounded-[var(--radius-sm)] border border-border bg-surface-subtle px-2.5 py-1 font-mono text-[11px] text-muted-foreground">
              <span>诊断编号：#{error.digest}</span>
              <button
                type="button"
                onClick={() => void copyDigest()}
                aria-label="复制诊断编号"
                className="text-secondary-foreground hover:text-foreground"
              >
                {copied ? (
                  <Check className="h-3 w-3 text-success" aria-hidden="true" />
                ) : (
                  <Copy className="h-3 w-3" aria-hidden="true" />
                )}
              </button>
            </div>
          ) : null}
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
