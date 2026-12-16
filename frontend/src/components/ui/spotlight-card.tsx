"use client";

import type { CSSProperties, MouseEvent, ReactNode } from "react";

interface SpotlightCardProps {
  children: ReactNode;
  className?: string;
  style?: CSSProperties;
}

/**
 * Pure CSS Spotlight Card (React Bits SpotlightCard-TS-TW adapted).
 * Spotlight opacity is controlled per-theme via `--spotlight-opacity`.
 */
export function SpotlightCard({ children, className = "", style }: SpotlightCardProps) {
  function handleMouseMove(e: MouseEvent<HTMLDivElement>) {
    const rect = e.currentTarget.getBoundingClientRect();
    e.currentTarget.style.setProperty("--spot-x", `${e.clientX - rect.left}px`);
    e.currentTarget.style.setProperty("--spot-y", `${e.clientY - rect.top}px`);
  }

  return (
    <div
      onMouseMove={handleMouseMove}
      className={`ol-spotlight-card border border-border bg-surface ${className}`}
      style={{
        borderRadius: "var(--radius)",
        boxShadow: "var(--card-shadow)",
        ...style,
      }}
    >
      <div className="relative z-10">{children}</div>
    </div>
  );
}
