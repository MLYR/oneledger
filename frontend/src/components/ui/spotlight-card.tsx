"use client";
// 纯 CSS 聚光灯卡片容器：通过鼠标坐标写入 CSS 变量控制局部高光跟随。

import type { CSSProperties, MouseEvent, ReactNode } from "react";

interface SpotlightCardProps {
  children: ReactNode;
  className?: string;
  style?: CSSProperties;
}

/**
 * 纯 CSS 聚光灯卡片（适配自 React Bits SpotlightCard-TS-TW）。
 * 聚光透明度由主题变量 --spotlight-opacity 控制；子节点保持 z-index 1 以兼容 flex/grid 布局。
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
