"use client";
// 通用确认弹窗（alertdialog）：用于删除/归档等高风险操作，支持 Esc 关闭与忙碌态防重复提交。

import { useEffect } from "react";
import { AlertTriangle, X } from "lucide-react";

interface ConfirmDialogProps {
  open: boolean;
  title: string;
  description: string;
  details?: string[];
  confirmLabel?: string;
  cancelLabel?: string;
  variant?: "danger" | "primary";
  busy?: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}

export function ConfirmDialog({
  open,
  title,
  description,
  details,
  confirmLabel = "确认执行",
  cancelLabel = "取消",
  variant = "danger",
  busy = false,
  onConfirm,
  onCancel,
}: ConfirmDialogProps) {
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape" && !busy) onCancel();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, busy, onCancel]);

  if (!open) return null;

  return (
    <div
      className="ol-overlay-backdrop fixed inset-0 z-[70] flex items-center justify-center p-4"
      role="alertdialog"
      aria-modal="true"
      aria-labelledby="ol-confirm-title"
      aria-describedby="ol-confirm-desc"
      onClick={() => {
        if (!busy) onCancel();
      }}
    >
      <div
        className="ol-dialog-panel w-full max-w-md p-5 text-foreground"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-3">
          <div className="flex items-start gap-3">
            <span
              className="grid h-9 w-9 shrink-0 place-items-center rounded-[var(--radius-sm)] border"
              style={
                variant === "danger"
                  ? {
                      backgroundColor: "var(--danger-soft)",
                      borderColor: "var(--danger-border)",
                      color: "var(--danger)",
                    }
                  : {
                      backgroundColor: "var(--accent-soft)",
                      borderColor: "var(--accent-border)",
                      color: "var(--accent-ink)",
                    }
              }
              aria-hidden="true"
            >
              <AlertTriangle className="h-4 w-4" />
            </span>
            <div>
              <h2 id="ol-confirm-title" className="text-[15px] font-bold text-foreground">
                {title}
              </h2>
              <p id="ol-confirm-desc" className="mt-1 text-xs leading-relaxed text-muted-foreground">
                {description}
              </p>
            </div>
          </div>

          <button
            type="button"
            disabled={busy}
            onClick={onCancel}
            aria-label="关闭确认框"
            className="rounded-[var(--radius-sm)] p-1 text-muted-foreground hover:bg-surface-subtle hover:text-foreground disabled:opacity-50"
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        {details && details.length > 0 ? (
          <ul className="ol-metric-well mt-4 space-y-1.5 px-3.5 py-2.5 text-xs text-secondary-foreground">
            {details.map((line) => (
              <li key={line} className="flex items-start gap-2">
                <span className="mt-1.5 h-1.5 w-1.5 shrink-0 rounded-full bg-muted-foreground" />
                <span>{line}</span>
              </li>
            ))}
          </ul>
        ) : null}

        <div className="mt-5 flex items-center justify-end gap-2">
          <button
            type="button"
            disabled={busy}
            onClick={onCancel}
            className="ol-tool-btn disabled:opacity-50"
          >
            {cancelLabel}
          </button>
          <button
            type="button"
            disabled={busy}
            onClick={onConfirm}
            className={
              variant === "danger"
                ? "ol-tool-btn-danger disabled:opacity-50"
                : "ol-tool-btn-primary disabled:opacity-50"
            }
          >
            {busy ? "处理中..." : confirmLabel}
          </button>
        </div>
      </div>
    </div>
  );
}
