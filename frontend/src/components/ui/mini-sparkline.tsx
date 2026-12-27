"use client";
// 迷你趋势折线图（纯 SVG）：通过 GSAP strokeDashoffset 绘制路径并按涨跌方向绑定语义色。

import { useEffect, useRef } from "react";
import gsap from "gsap";
import { prefersReducedMotion } from "@/lib/motion";

interface MiniSparklineProps {
  values: string[];
  className?: string;
  label?: string;
}

export function MiniSparkline({ values, className = "", label = "近14日走势" }: MiniSparklineProps) {
  const pathRef = useRef<SVGPathElement | null>(null);
  const dotRef = useRef<SVGCircleElement | null>(null);

  const nums = values.map((v) => Number(v)).filter((n) => Number.isFinite(n));
  const sig = nums.join(",");

  useEffect(() => {
    const pathEl = pathRef.current;
    const dotEl = dotRef.current;
    if (!pathEl || prefersReducedMotion() || nums.length < 2) return;
    let total = 0;
    try {
      total = pathEl.getTotalLength();
    } catch {
      total = 0;
    }
    if (total <= 0) return;

    gsap.killTweensOf(pathEl);
    gsap.set(pathEl, { strokeDasharray: total, strokeDashoffset: total });
    const t = gsap.to(pathEl, {
      strokeDashoffset: 0,
      duration: 0.6,
      ease: "power2.out",
      onComplete: () => {
        gsap.set(pathEl, { clearProps: "strokeDasharray,strokeDashoffset" });
      },
    });
    let dt: gsap.core.Tween | null = null;
    if (dotEl) {
      gsap.killTweensOf(dotEl);
      dt = gsap.fromTo(
        dotEl,
        { opacity: 0, scale: 0, transformOrigin: "center center" },
        { opacity: 1, scale: 1, duration: 0.25, delay: 0.42, ease: "power2.out", clearProps: "transform,opacity" },
      );
    }
    return () => {
      t.kill();
      dt?.kill();
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sig]);

  if (nums.length < 2) {
    return <span className="text-[11px] text-muted-foreground">--</span>;
  }

  const width = 76;
  const height = 24;
  const padY = 3;
  const minVal = Math.min(...nums);
  const maxVal = Math.max(...nums);
  const span = maxVal - minVal || 1;

  const coords = nums.map((val, idx) => {
    const x = (idx / (nums.length - 1)) * (width - 4) + 2;
    const y = height - padY - ((val - minVal) / span) * (height - padY * 2);
    return { x, y };
  });

  const path = coords
    .map((c, idx) => `${idx === 0 ? "M" : "L"} ${c.x.toFixed(1)} ${c.y.toFixed(1)}`)
    .join(" ");

  const first = nums[0];
  const last = nums[nums.length - 1];
  const strokeColor =
    last > first
      ? "var(--pnl-up)"
      : last < first
        ? "var(--pnl-down)"
        : "var(--muted-foreground)";

  const lastCoord = coords[coords.length - 1];

  return (
    <svg
      viewBox={`0 0 ${width} ${height}`}
      className={`h-6 w-[76px] shrink-0 overflow-visible ${className}`}
      role="img"
      aria-label={label}
    >
      <path
        ref={pathRef}
        d={path}
        fill="none"
        stroke={strokeColor}
        strokeWidth="1.7"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <circle ref={dotRef} cx={lastCoord.x} cy={lastCoord.y} r="2.2" fill={strokeColor} />
    </svg>
  );
}
