"use client";

import { useEffect, useId, useRef, useState } from "react";
import { Info } from "lucide-react";

interface QdiiEstimateBadgeProps {
  isEstimated: boolean;
  valuationTier?: string | null;
  valuationDetail?: string | null;
  navDate?: string | null;
  stale?: boolean;
  asOf?: string | null;
  onConfigureClick?: () => void;
}

const TIER_LABEL_MAP: Record<string, string> = {
  tier1_proxy_index: "Tier 1 · 指数/ETF 映射估算",
  tier2_top10_holdings: "Tier 2 · 季报前十大重仓穿透",
  tier3_official_nav: "Tier 3 · 官方最新净值",
};

function formatTime(iso?: string | null): string {
  if (!iso) return "";
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso;
  return dt.toLocaleString("zh-CN", {
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  });
}

export function QdiiEstimateBadge({
  isEstimated,
  valuationTier,
  valuationDetail,
  navDate,
  stale = false,
  asOf,
  onConfigureClick,
}: QdiiEstimateBadgeProps) {
  const [open, setOpen] = useState(false);
  const containerRef = useRef<HTMLSpanElement | null>(null);
  const tooltipId = useId();

  useEffect(() => {
    if (!open) return;
    const handleOutside = (event: MouseEvent) => {
      if (containerRef.current && !containerRef.current.contains(event.target as Node)) {
        setOpen(false);
      }
    };
    const handleKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") setOpen(false);
    };
    document.addEventListener("mousedown", handleOutside);
    window.addEventListener("keydown", handleKey);
    return () => {
      document.removeEventListener("mousedown", handleOutside);
      window.removeEventListener("keydown", handleKey);
    };
  }, [open]);

  if (!isEstimated) return null;

  const tierLabel = valuationTier
    ? (TIER_LABEL_MAP[valuationTier] ?? valuationTier)
    : "盘中实时估值";

  return (
    <span
      ref={containerRef}
      className="relative inline-flex items-center align-middle"
      onMouseEnter={() => setOpen(true)}
      onMouseLeave={() => setOpen(false)}
    >
      <button
        type="button"
        aria-label="查看 QDII 盘中估值来源说明"
        aria-describedby={open ? tooltipId : undefined}
        aria-expanded={open}
        onClick={(e) => {
          e.stopPropagation();
          setOpen((prev) => !prev);
        }}
        className="inline-flex h-5 items-center gap-0.5 border border-primary/30 bg-primary/10 px-1.5 text-[11px] font-semibold leading-none text-primary transition-opacity hover:opacity-90 focus-visible:outline-none focus-visible:ring-1 focus-visible:ring-primary"
        style={{ borderRadius: "calc(var(--radius) * 0.65)" }}
      >
        <span>估</span>
        <Info className="h-3 w-3 shrink-0 opacity-80" aria-hidden="true" />
      </button>

      {open ? (
        <div
          id={tooltipId}
          role="tooltip"
          className="absolute bottom-full left-1/2 z-40 mb-2 w-64 max-w-[calc(100vw-2rem)] -translate-x-1/2 border border-border bg-surface p-3 text-left text-xs text-foreground"
          style={{
            borderRadius: "var(--radius)",
            boxShadow: "var(--card-shadow)",
          }}
        >
          <div className="flex items-center justify-between gap-2">
            <span className="font-semibold text-foreground">{tierLabel}</span>
            {stale ? (
              <span
                className="border border-border bg-background px-1.5 py-0.5 text-[10px] font-medium text-muted-foreground"
                style={{ borderRadius: "calc(var(--radius) * 0.5)" }}
              >
                缓存降级
              </span>
            ) : null}
          </div>

          {valuationDetail ? (
            <p className="mt-1.5 leading-relaxed text-muted-foreground">{valuationDetail}</p>
          ) : null}

          <dl className="mt-2 space-y-1 border-t border-border pt-2 text-[11px] text-muted-foreground">
            {navDate ? (
              <div className="flex items-center justify-between gap-2">
                <dt>基准官方净值日</dt>
                <dd className="font-medium text-foreground tabular-nums">{navDate}</dd>
              </div>
            ) : null}
            {asOf ? (
              <div className="flex items-center justify-between gap-2">
                <dt>估值更新时间</dt>
                <dd className="tabular-nums">{formatTime(asOf)}</dd>
              </div>
            ) : null}
          </dl>

          {onConfigureClick ? (
            <button
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                setOpen(false);
                onConfigureClick();
              }}
              className="mt-2.5 w-full border border-border bg-background px-2.5 py-1.5 text-center text-[11px] font-medium text-foreground transition-colors hover:border-primary hover:text-primary"
              style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
            >
              微调映射标的与仓位系数
            </button>
          ) : null}
        </div>
      ) : null}
    </span>
  );
}
