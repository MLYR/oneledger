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
 * Direct children stay at z-index 1 via CSS so layout flex/grid applies directly.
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
      className={`ol-spotlight-card ol-surface-card ${className}`}
      style={style}
    >
      {children}
    </div>
  );
}
