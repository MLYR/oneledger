"use client";
// 洞见账方向 C（精密圆线 + 单一焦点圆点）统一分类图标组件：50 枚 24×24 几何 SVG。

import { CATEGORY_GLYPH_MAP, CATEGORY_ICON_OPTIONS } from "@/components/ui/category-icon-paths";

export { CATEGORY_ICON_OPTIONS };

interface CategoryIconProps {
  icon?: string | null;
  className?: string;
}

const DEFAULT_GLYPH = CATEGORY_GLYPH_MAP.coins;

/**
 * 洞见账方向 C 线性分类图标（与移动端 `category_glyph_registry.dart` 及原生浮卡 100% 同源）。
 * 统一 24×24 光学栅格、`1.75px` 圆头描边与唯一实心焦点圆点，绑定 currentColor 自动适配亮暗主题。
 */
export function CategoryIcon({ icon, className = "h-4 w-4" }: CategoryIconProps) {
  const key = (icon ?? "").trim().toLowerCase();
  const def = CATEGORY_GLYPH_MAP[key] ?? DEFAULT_GLYPH;
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.75}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      {def.strokes.map((d, i) => (
        <path key={i} d={d} />
      ))}
      {def.dots.map(([cx, cy, r], i) => (
        <circle key={`d-${i}`} cx={cx} cy={cy} r={r} fill="currentColor" stroke="none" />
      ))}
    </svg>
  );
}
