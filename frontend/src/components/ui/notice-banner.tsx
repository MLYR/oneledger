"use client";
// 通用消息提示横幅：支持 success/info/warning/error 四种语义色与自动收起倒计时。

import { useEffect } from "react";
import { AlertCircle, CheckCircle2, Info, X } from "lucide-react";

interface NoticeBannerProps {
  message: string | null;
  variant?: "success" | "info" | "warning" | "error";
  autoHideMs?: number;
  onDismiss?: () => void;
  action?: React.ReactNode;
}

export function NoticeBanner({
  message,
  variant = "info",
  autoHideMs,
  onDismiss,
  action,
}: NoticeBannerProps) {
  useEffect(() => {
    if (!message || !autoHideMs || !onDismiss) return;
    const timer = window.setTimeout(onDismiss, autoHideMs);
    return () => window.clearTimeout(timer);
  }, [message, autoHideMs, onDismiss]);

  if (!message) return null;

  const isError = variant === "error";
  const isSuccess = variant === "success";
  const isWarning = variant === "warning";

  const boxStyle = isError
    ? {
        backgroundColor: "var(--danger-soft)",
        borderColor: "var(--danger-border)",
        color: "var(--danger)",
      }
    : isSuccess
      ? {
          backgroundColor: "var(--success-soft)",
          borderColor: "var(--success-border)",
          color: "var(--success)",
        }
      : isWarning
        ? {
            backgroundColor: "var(--surface-subtle)",
            borderColor: "var(--warning)",
            color: "var(--warning)",
          }
        : {
            backgroundColor: "var(--accent-soft)",
            borderColor: "var(--accent-border)",
            color: "var(--accent-ink)",
          };

  return (
    <div
      role={isError ? "alert" : "status"}
      aria-live={isError ? "assertive" : "polite"}
      className="flex flex-wrap items-center justify-between gap-2 rounded-[var(--radius)] border px-3.5 py-2.5 text-xs font-medium"
      style={boxStyle}
    >
      <div className="flex min-w-0 flex-1 items-center gap-2">
        {isError ? (
          <AlertCircle className="h-4 w-4 shrink-0" aria-hidden="true" />
        ) : isSuccess ? (
          <CheckCircle2 className="h-4 w-4 shrink-0" aria-hidden="true" />
        ) : (
          <Info className="h-4 w-4 shrink-0" aria-hidden="true" />
        )}
        <span className="leading-relaxed">{message}</span>
      </div>

      <div className="flex shrink-0 items-center gap-2">
        {action}
        {onDismiss ? (
          <button
            type="button"
            onClick={onDismiss}
            aria-label="关闭提示"
            className="rounded p-0.5 opacity-75 transition-opacity hover:opacity-100"
          >
            <X className="h-3.5 w-3.5" aria-hidden="true" />
          </button>
        ) : null}
      </div>
    </div>
  );
}
