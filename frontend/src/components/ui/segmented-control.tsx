"use client";
// 分段切换器：基于 GSAP 驱动弹性滑动高亮胶囊，并配合 ResizeObserver 响应尺寸变化。

import { useCallback, useLayoutEffect, useRef } from "react";
import gsap from "gsap";
import { prefersReducedMotion } from "@/lib/motion";

export interface SegmentedOption<T extends string> {
  value: T;
  label: string;
  count?: number;
}

interface SegmentedControlProps<T extends string> {
  options: Array<SegmentedOption<T>>;
  value: T;
  onChange: (value: T) => void;
  ariaLabel: string;
  className?: string;
  fullWidth?: boolean;
}

export function SegmentedControl<T extends string>({
  options,
  value,
  onChange,
  ariaLabel,
  className = "",
  fullWidth = false,
}: SegmentedControlProps<T>) {
  const wrapRef = useRef<HTMLDivElement | null>(null);
  const pillRef = useRef<HTMLDivElement | null>(null);
  const positionedRef = useRef(false);

  // 测量激活按钮位置并平移底色胶囊；首次挂载直接落位，后续切换走平滑缓动
  const syncPill = useCallback((animate: boolean) => {
    const wrap = wrapRef.current;
    const pill = pillRef.current;
    if (!wrap || !pill) return;
    const active = wrap.querySelector<HTMLElement>('[data-active="true"]');
    if (!active) {
      gsap.set(pill, { opacity: 0, width: 0 });
      return;
    }
    const wr = wrap.getBoundingClientRect();
    const ar = active.getBoundingClientRect();
    const x = ar.left - wr.left + wrap.scrollLeft - 3;
    const w = ar.width;

    gsap.killTweensOf(pill);
    if (animate && !prefersReducedMotion()) {
      gsap.to(pill, { x, width: w, opacity: 1, duration: 0.26, ease: "power3.out" });
    } else {
      gsap.set(pill, { x, width: w, opacity: 1 });
    }
  }, []);

  useLayoutEffect(() => {
    const raf = window.requestAnimationFrame(() => {
      syncPill(positionedRef.current);
      positionedRef.current = true;
    });
    const wrap = wrapRef.current;
    const ro =
      typeof ResizeObserver !== "undefined" && wrap
        ? new ResizeObserver(() => syncPill(false))
        : null;
    if (ro && wrap) ro.observe(wrap);
    return () => {
      window.cancelAnimationFrame(raf);
      ro?.disconnect();
    };
  }, [value, options.length, syncPill]);

  return (
    <div
      ref={wrapRef}
      role="tablist"
      aria-label={ariaLabel}
      className={`ol-segmented relative ${fullWidth ? "flex w-full" : ""} ${className}`}
    >
      <div
        ref={pillRef}
        aria-hidden="true"
        className="pointer-events-none absolute top-[3px] left-[3px] z-[1] h-[calc(100%-6px)] rounded-[calc(var(--radius-sm)-2px)] bg-surface"
        style={{ boxShadow: "var(--nav-indicator-shadow)", width: 0 }}
      />
      {options.map((opt) => {
        const active = opt.value === value;
        return (
          <button
            key={opt.value}
            type="button"
            role="tab"
            aria-selected={active}
            data-active={active ? "true" : "false"}
            onClick={() => onChange(opt.value)}
            className={`ol-segmented-item relative z-[2] !bg-transparent !shadow-none ${fullWidth ? "flex-1" : ""}`}
          >
            <span>{opt.label}</span>
            {opt.count !== undefined ? (
              <span className="font-mono text-[11px] font-medium tabular-nums">
                ({opt.count})
              </span>
            ) : null}
          </button>
        );
      })}
    </div>
  );
}
